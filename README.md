# Análise de Manutenção Preditiva (AI4I 2020)

Projeto de análise de dados e Business Intelligence sobre falhas de máquinas, com o dataset público **AI4I 2020 Predictive Maintenance** (UCI Machine Learning Repository). A trilha completa é: **Python (Pandas) → SQL Server (T-SQL) → Power BI**.

![Dashboard](powerbi/dashboard.png)

## Objetivo

Entender quando e como as falhas acontecem em um processo industrial: qual tipo de produto falha mais, como o desgaste da ferramenta influencia as falhas, quais modos de falha são mais frequentes e quais condições de operação se associam às falhas.

## Principais resultados

- **10.000 registros**, **339 falhas** (taxa de **3,39%**).
- Produtos do tipo **L** têm a maior taxa de falha (3,92%); o tipo **H**, a menor (2,09%).
- Com desgaste da ferramenta **acima de 200 min**, a taxa de falha chega a **15,49%** (contra 2,2% a 2,9% nas demais faixas). Essa faixa tem só 7,6% dos registros, mas concentra **34,8% das falhas**.
- Modos de falha mais frequentes: **HDF** (dissipação de calor, 30,8%), **OSF** (sobrecarga, 26,3%) e **PWF** (potência, 25,5%). Juntos somam 82,6% das ocorrências.
- Registros com falha operaram, em média, com **torque maior** (50,2 Nm contra 39,6 Nm) e **ferramenta mais desgastada** (143,8 min contra 106,7 min).

## Etapas do projeto

### 1. Python: tratamento e preparação (`python/limpeza.py`)
- Leitura do CSV original e verificação de qualidade: nulos (0), linhas duplicadas (0), `UDI` e `Product ID` únicos.
- Padronização dos nomes de colunas (snake_case, sem acentos nem unidades) e validações de domínio (tipos L/M/H, falha 0/1, desgaste não negativo).
- Criação da faixa de desgaste (0-50, 51-100, 101-150, 151-200, 200+).
- Separação em tabelas relacionais (fato e dimensões) e exportação para `dados_tratados/`.

### 2. SQL Server: banco relacional e consultas (`sql/`)
- `01_criar_banco.sql`: cria o banco `ManutencaoPreditiva`, as tabelas com chaves primárias e estrangeiras e carrega os CSVs com `BULK INSERT`.
- `02_consultas.sql`: 8 consultas analíticas com **JOINs, CTEs e funções de janela** (`SUM() OVER`, `RANK()`, `ROW_NUMBER() OVER (PARTITION BY ...)`, soma acumulada para análise de Pareto).

### 3. Power BI: dashboard (`powerbi/`)
- Modelo com relacionamentos muitos-para-um e medidas em DAX (Total Registros, Total Falhas, Taxa de Falha %).
- Visuais: cartões de KPI, taxa de falha por tipo de produto, taxa de falha por faixa de desgaste e ocorrências por modo de falha.

## Modelo de dados

| Tabela | Tipo | Descrição |
|---|---|---|
| `leituras` | Fato | 10.000 linhas, uma por leitura de máquina |
| `falhas` | Fato | Uma linha por registro e modo de falha (um registro pode ter mais de um modo) |
| `dim_tipo_produto` | Dimensão | Tipos de produto (L, M, H) |
| `dim_modo_falha` | Dimensão | Modos de falha (TWF, HDF, PWF, OSF, RNF) |

Relacionamentos: `leituras[tipo]` → `dim_tipo_produto[tipo]`, `falhas[udi]` → `leituras[udi]`, `falhas[modo]` → `dim_modo_falha[modo]`.

## Qualidade dos dados: pontos de atenção

A verificação encontrou duas inconsistências no dataset original, mantidas como estão e documentadas na consulta Q8:
- **9 falhas** (`Machine failure = 1`) sem nenhum modo de falha registrado.
- **18 registros** com modo de falha marcado, mas sem falha. Por isso a tabela `falhas` tem 373 linhas, mais que as 339 falhas.

## Como reproduzir

1. Instale o Python 3 com Pandas (`pip install pandas`).
2. Na pasta do projeto: `python python/limpeza.py` (gera `dados_tratados/`).
3. No SSMS, abra `sql/01_criar_banco.sql`, ajuste o caminho da variável `@pasta` para a pasta `dados_tratados` e execute. Depois execute `sql/02_consultas.sql`.
4. Abra `powerbi/dashboard_manutencao.pbix` no Power BI Desktop.

## Estrutura do repositório

```
dados_originais/   # CSV original do UCI
dados_tratados/    # CSVs gerados pelo Python (carregados no SQL Server)
python/            # limpeza.py
sql/               # 01_criar_banco.sql e 02_consultas.sql
powerbi/           # dashboard_manutencao.pbix, dashboard.png e PDF
README.md
```

## Ferramentas

Python, Pandas, SQL Server 2019, T-SQL, SSMS e Power BI Desktop.

## Fonte dos dados

S. Matzka, *AI4I 2020 Predictive Maintenance Dataset*, UCI Machine Learning Repository.
