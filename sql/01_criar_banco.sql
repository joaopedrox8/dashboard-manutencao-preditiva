/* ============================================================================
   01_criar_banco.sql
   Projeto: Dashboard de Manutencao Preditiva (base AI4I 2020 - UCI)
   SGBD:    Microsoft SQL Server (T-SQL) 2017+

   O que este script faz:
     1) Cria o banco ManutencaoPreditiva
     2) Carrega o CSV original (dados_originais/ai4i2020.csv) numa tabela de staging
     3) Monta o modelo final, o mesmo do Power BI:
          dim_tipo_produto  1 --- N  leituras  1 --- N  falhas  N --- 1  dim_modo_falha
     4) Valida as contagens (esperado: 10.000 leituras | 339 falhas | 3,39%)

   ANTES DE RODAR: ajuste o caminho do CSV na variavel @caminho_csv (secao 2).
   O arquivo precisa estar numa pasta que o servico do SQL Server consiga ler
   (ex.: C:\dados\ai4i2020.csv). Pasta de Downloads/Documentos costuma dar erro
   de permissao.
   ============================================================================ */

-- 1) BANCO -------------------------------------------------------------------
IF DB_ID(N'ManutencaoPreditiva') IS NULL
    CREATE DATABASE ManutencaoPreditiva;
GO

USE ManutencaoPreditiva;
GO

-- Limpa objetos antigos (ordem inversa das dependencias) para o script poder ser rodado de novo
DROP TABLE IF EXISTS dbo.falhas;
DROP TABLE IF EXISTS dbo.leituras;
DROP TABLE IF EXISTS dbo.dim_modo_falha;
DROP TABLE IF EXISTS dbo.dim_tipo_produto;
DROP TABLE IF EXISTS dbo.stg_ai4i;
GO

-- 2) STAGING: espelho do CSV original ---------------------------------------
CREATE TABLE dbo.stg_ai4i (
    udi              INT,
    product_id       VARCHAR(10),
    tipo             CHAR(1),
    temp_ar_k        DECIMAL(5,1),   -- Air temperature [K]
    temp_processo_k  DECIMAL(5,1),   -- Process temperature [K]
    rotacao_rpm      INT,            -- Rotational speed [rpm]
    torque_nm        DECIMAL(5,1),   -- Torque [Nm]
    desgaste_min     INT,            -- Tool wear [min]
    falha            BIT,            -- Machine failure
    twf              BIT,            -- Tool wear failure
    hdf              BIT,            -- Heat dissipation failure
    pwf              BIT,            -- Power failure
    osf              BIT,            -- Overstrain failure
    rnf              BIT             -- Random failures
);
GO

DECLARE @caminho_csv NVARCHAR(260) = N'C:\dados\ai4i2020.csv';   -- <<< AJUSTE AQUI
DECLARE @sql NVARCHAR(MAX) = N'
BULK INSERT dbo.stg_ai4i
FROM ''' + @caminho_csv + N'''
WITH (
    FORMAT          = ''CSV'',
    FIRSTROW        = 2,            -- pula o cabecalho
    FIELDTERMINATOR = '','',
    CODEPAGE        = ''65001'',    -- UTF-8 (o arquivo tem BOM)
    TABLOCK
);';
EXEC sys.sp_executesql @sql;
GO

-- 3) DIMENSOES --------------------------------------------------------------
CREATE TABLE dbo.dim_tipo_produto (
    tipo        CHAR(1)      NOT NULL CONSTRAINT PK_dim_tipo_produto PRIMARY KEY,
    descricao   VARCHAR(30)  NOT NULL   -- variante de qualidade do produto
);

INSERT INTO dbo.dim_tipo_produto (tipo, descricao) VALUES
    ('L', 'Low (qualidade baixa)'),
    ('M', 'Medium (qualidade media)'),
    ('H', 'High (qualidade alta)');

CREATE TABLE dbo.dim_modo_falha (
    modo        CHAR(3)      NOT NULL CONSTRAINT PK_dim_modo_falha PRIMARY KEY,
    descricao   VARCHAR(60)  NOT NULL
);

INSERT INTO dbo.dim_modo_falha (modo, descricao) VALUES
    ('TWF', 'Tool wear failure (desgaste da ferramenta)'),
    ('HDF', 'Heat dissipation failure (dissipacao de calor)'),
    ('PWF', 'Power failure (falha de potencia)'),
    ('OSF', 'Overstrain failure (sobrecarga)'),
    ('RNF', 'Random failure (falha aleatoria)');
GO

-- 4) FATO: leituras ----------------------------------------------------------
CREATE TABLE dbo.leituras (
    udi              INT           NOT NULL CONSTRAINT PK_leituras PRIMARY KEY,
    product_id       VARCHAR(10)   NOT NULL,
    tipo             CHAR(1)       NOT NULL,
    temp_ar_k        DECIMAL(5,1)  NOT NULL,
    temp_processo_k  DECIMAL(5,1)  NOT NULL,
    rotacao_rpm      INT           NOT NULL,
    torque_nm        DECIMAL(5,1)  NOT NULL,
    desgaste_min     INT           NOT NULL,
    falha            BIT           NOT NULL,
    CONSTRAINT FK_leituras_tipo FOREIGN KEY (tipo) REFERENCES dbo.dim_tipo_produto (tipo)
);

INSERT INTO dbo.leituras
    (udi, product_id, tipo, temp_ar_k, temp_processo_k, rotacao_rpm, torque_nm, desgaste_min, falha)
SELECT udi, product_id, tipo, temp_ar_k, temp_processo_k, rotacao_rpm, torque_nm, desgaste_min, falha
FROM dbo.stg_ai4i;
GO

-- 5) FALHAS: uma linha por (leitura com falha, modo de falha) -----------------
--    Colunas TWF/HDF/PWF/OSF/RNF viram linhas (UNPIVOT manual com CROSS APPLY).
--    Considera so leituras com falha = 1, para bater com as 339 falhas do dashboard.
--    Uma falha pode ter mais de um modo; por isso falhas tem mais linhas que 339.
CREATE TABLE dbo.falhas (
    udi    INT      NOT NULL,
    modo   CHAR(3)  NOT NULL,
    CONSTRAINT PK_falhas PRIMARY KEY (udi, modo),
    CONSTRAINT FK_falhas_leituras FOREIGN KEY (udi)  REFERENCES dbo.leituras (udi),
    CONSTRAINT FK_falhas_modo     FOREIGN KEY (modo) REFERENCES dbo.dim_modo_falha (modo)
);

INSERT INTO dbo.falhas (udi, modo)
SELECT s.udi, m.modo
FROM dbo.stg_ai4i AS s
CROSS APPLY (VALUES ('TWF', s.twf),
                    ('HDF', s.hdf),
                    ('PWF', s.pwf),
                    ('OSF', s.osf),
                    ('RNF', s.rnf)) AS m (modo, flag)
WHERE s.falha = 1
  AND m.flag  = 1;
GO

-- 6) VALIDACAO ---------------------------------------------------------------
-- Esperado: 10000 | 339 | 3,39
SELECT
    COUNT(*)                                       AS total_registros,
    SUM(CAST(falha AS INT))                        AS total_falhas,
    CAST(100.0 * SUM(CAST(falha AS INT)) / COUNT(*) AS DECIMAL(5,2)) AS taxa_falha_pct
FROM dbo.leituras;

-- Esperado: 355 linhas (TWF 46, HDF 115, PWF 95, OSF 98, RNF 1).
-- Sao mais que 339 porque algumas falhas tem mais de um modo; e 9 falhas
-- da base original nao tem nenhum modo marcado, entao ficam so em leituras.
SELECT modo, COUNT(*) AS qtd FROM dbo.falhas GROUP BY modo ORDER BY qtd DESC;
SELECT COUNT(*) AS linhas_em_falhas FROM dbo.falhas;

-- (opcional) depois de conferir, a staging pode ser apagada:
-- DROP TABLE dbo.stg_ai4i;
