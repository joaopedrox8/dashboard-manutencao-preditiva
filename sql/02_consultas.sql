/* ============================================================================
   02_consultas.sql
   Projeto: Dashboard de Manutencao Preditiva (base AI4I 2020 - UCI)
   SGBD:    Microsoft SQL Server (T-SQL)
   Pre-requisito: ter rodado 01_criar_banco.sql

   Consultas que respondem as mesmas perguntas do dashboard do Power BI.
   Os valores esperados estao nos comentarios, para conferir.
   ============================================================================ */

USE ManutencaoPreditiva;
GO

-- 1) KPIs gerais (cartoes do dashboard) ---------------------------------------
-- Esperado: 10000 | 339 | 3,39
SELECT
    COUNT(*)                                                         AS total_registros,
    SUM(CAST(falha AS INT))                                          AS total_falhas,
    CAST(100.0 * SUM(CAST(falha AS INT)) / COUNT(*) AS DECIMAL(5,2)) AS taxa_falha_pct
FROM dbo.leituras;

-- 2) Taxa de falha por tipo de produto ----------------------------------------
-- Esperado: L 6000 | 235 | 3,92   M 2997 | 83 | 2,77   H 1003 | 21 | 2,09
SELECT
    t.tipo,
    t.descricao,
    COUNT(*)                                                         AS registros,
    SUM(CAST(l.falha AS INT))                                        AS falhas,
    CAST(100.0 * SUM(CAST(l.falha AS INT)) / COUNT(*) AS DECIMAL(5,2)) AS taxa_falha_pct
FROM dbo.leituras AS l
JOIN dbo.dim_tipo_produto AS t ON t.tipo = l.tipo
GROUP BY t.tipo, t.descricao
ORDER BY taxa_falha_pct DESC;

-- 3) Falhas por modo de falha --------------------------------------------------
-- Esperado: HDF 115 | OSF 98 | PWF 95 | TWF 46 | RNF 1
SELECT
    m.modo,
    m.descricao,
    COUNT(*) AS ocorrencias
FROM dbo.falhas AS f
JOIN dbo.dim_modo_falha AS m ON m.modo = f.modo
GROUP BY m.modo, m.descricao
ORDER BY ocorrencias DESC;

-- 4) Taxa de falha por faixa de desgaste da ferramenta ------------------------
-- Esperado: 0-49 2349|52|2,21   50-99 2271|51|2,25   100-149 2290|52|2,27
--           150-199 2289|61|2,66   200+ 801|123|15,36
-- (a taxa dispara a partir de 200 min de desgaste)
WITH faixas AS (
    SELECT
        falha,
        CASE
            WHEN desgaste_min < 50  THEN '0-49'
            WHEN desgaste_min < 100 THEN '50-99'
            WHEN desgaste_min < 150 THEN '100-149'
            WHEN desgaste_min < 200 THEN '150-199'
            ELSE                         '200+'
        END AS faixa_desgaste
    FROM dbo.leituras
)
SELECT
    faixa_desgaste,
    COUNT(*)                                                         AS registros,
    SUM(CAST(falha AS INT))                                          AS falhas,
    CAST(100.0 * SUM(CAST(falha AS INT)) / COUNT(*) AS DECIMAL(5,2)) AS taxa_falha_pct
FROM faixas
GROUP BY faixa_desgaste
ORDER BY MIN(CASE faixa_desgaste WHEN '0-49' THEN 1 WHEN '50-99' THEN 2
                                 WHEN '100-149' THEN 3 WHEN '150-199' THEN 4 ELSE 5 END);

-- 5) Perfil medio: leituras com falha x sem falha -----------------------------
-- Esperado (falha=1): ar 300,89 | processo 310,29 | rpm 1496,49 | torque 50,17 | desgaste 143,78
-- Esperado (falha=0): ar 299,97 | processo 310,00 | rpm 1540,26 | torque 39,63 | desgaste 106,69
-- Leitura: maquinas que falham operam com mais torque, menos rotacao e mais desgaste.
SELECT
    CASE falha WHEN 1 THEN 'Com falha' ELSE 'Sem falha' END AS situacao,
    COUNT(*)                                     AS registros,
    CAST(AVG(temp_ar_k)       AS DECIMAL(6,2))   AS media_temp_ar_k,
    CAST(AVG(temp_processo_k) AS DECIMAL(6,2))   AS media_temp_processo_k,
    CAST(AVG(rotacao_rpm * 1.0) AS DECIMAL(7,2)) AS media_rotacao_rpm,
    CAST(AVG(torque_nm)       AS DECIMAL(6,2))   AS media_torque_nm,
    CAST(AVG(desgaste_min * 1.0) AS DECIMAL(6,2)) AS media_desgaste_min
FROM dbo.leituras
GROUP BY falha
ORDER BY falha DESC;

-- 6) Modo de falha mais comum dentro de cada tipo de produto (window function) -
WITH contagem AS (
    SELECT
        l.tipo,
        f.modo,
        COUNT(*) AS ocorrencias
    FROM dbo.falhas AS f
    JOIN dbo.leituras AS l ON l.udi = f.udi
    GROUP BY l.tipo, f.modo
),
ranking AS (
    SELECT
        tipo, modo, ocorrencias,
        ROW_NUMBER() OVER (PARTITION BY tipo ORDER BY ocorrencias DESC) AS posicao
    FROM contagem
)
SELECT tipo, modo, ocorrencias
FROM ranking
WHERE posicao = 1
ORDER BY tipo;

-- 7) Os 10 registros com maior desgaste que falharam --------------------------
SELECT TOP (10)
    l.udi, l.product_id, l.tipo, l.desgaste_min, l.torque_nm, l.rotacao_rpm,
    STRING_AGG(f.modo, ', ') AS modos_de_falha        -- STRING_AGG: SQL Server 2017+
FROM dbo.leituras AS l
LEFT JOIN dbo.falhas AS f ON f.udi = l.udi
WHERE l.falha = 1
GROUP BY l.udi, l.product_id, l.tipo, l.desgaste_min, l.torque_nm, l.rotacao_rpm
ORDER BY l.desgaste_min DESC, l.udi;

-- 8) Falhas sem modo registrado (qualidade de dados) --------------------------
-- Esperado: 9 linhas. Sao falhas da base original sem nenhum modo marcado.
SELECT l.udi, l.product_id, l.tipo
FROM dbo.leituras AS l
WHERE l.falha = 1
  AND NOT EXISTS (SELECT 1 FROM dbo.falhas AS f WHERE f.udi = l.udi);
