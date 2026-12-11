# Análise de Manutenção Preditiva (AI4I 2020)

Projeto de análise de dados e Business Intelligence sobre falhas de máquinas, com o dataset público **AI4I 2020 Predictive Maintenance** (UCI Machine Learning Repository). A trilha completa é: **Python (Pandas) → SQL Server (T-SQL) → Power BI**.

![Dashboard](dashboard.png)

## Objetivo

Entender quando e como as falhas acontecem em um processo industrial: qual tipo de produto falha mais, como o desgaste da ferramenta influencia as falhas, quais modos de falha são mais frequentes e quais condições de operação se associam às falhas.

## Principais resultados

- 10.000 registros, 339 falhas (taxa de **3,39%**).
- Produtos do tipo **L** têm a maior taxa de falha (3,92%); o tipo **H**, a menor (2,09%).
- Com desgaste da ferramenta acima de 200 min, a taxa de falha chega a **15,49%** (contra 2,2% a 2,9% nas demais faixas). Essa faixa tem só 7,6% dos registros, mas concentra 34,8% das falhas.
- Modos de falha mais frequentes: **HDF** (dissipação de calor, 30,8%), **OSF** (sobrecarga, 26,3%) e **PWF** (potência, 25,5%). Juntos somam 82,6% das ocorrências.
- Registros com falha operaram, em média, com torque maior (50,2 Nm contra 39,6 Nm) e ferramenta mais desgastada (143,8 min contra 106,7 min).

## Recomendações

Com base nos resultados acima (são associações observadas nos dados, não relações de causa comprovadas):

- **Priorizar a troca ou inspeção da ferramenta antes de 200 min de desgaste.** Passando desse ponto, a taxa de falha salta de cerca de 2% a 3% para 15%.
- **Acompanhar o torque.** Registros com falha operaram com torque médio de 50,2 Nm, contra 39,6 Nm nos demais.
- **Dar atenção especial aos produtos do tipo L**, que têm a maior taxa de falha (3,92%) e representam 60% dos registros.
- **Focar em dissipação de calor (HDF), sobrecarga (OSF) e potência (PWF)**, que concentram 82,6% das ocorrências de falha.

## Etapas do projeto

### 1. Python: tratamento e preparação (`python/limpeza.py`)

- Leitura do CSV original e verificação de qualidade: nulos (0), linhas duplicadas (0), UDI e Product ID únicos.
- Padronização dos nomes de colunas (snake_case, sem acentos nem unidades) e validações de domínio (tipos L/M/H, falha 0/1, desgaste não negativo).
- Criação da faixa de desgaste (0-50, 51-100, 101-150, 151-200, 200+).
- Separação em tabelas relacionais (fato e dimensões) e exportação para `dados_tratados/`.

### 2. SQL Server: banco relacional e consultas (`sql/`)

- `01_criar_banco.sql`: cria o banco `ManutencaoPreditiva`, carrega o CSV original (`dados_originais/ai4i2020.csv`) numa tabela de staging com `BULK INSERT` e monta o mesmo modelo do Power BI (`leituras`, `falhas`, `dim_tipo_produto` e `dim_modo_falha`), com chaves primárias e estrangeiras. Ao final, valida as contagens (10.000 registros, 339 falhas, 3,39%).
- `02_consultas.sql`: 8 consultas analíticas com JOINs, CTEs, `CASE` para faixas de desgaste, `ROW_NUMBER() OVER (PARTITION BY ...)` e `STRING_AGG`. Respondem às mesmas perguntas do dashboard e trazem os valores esperados nos comentários. A Q8 lista as falhas sem modo registrado.
- A Q4 usa faixas de desgaste de 0-49 até 200 ou mais. Por isso a taxa da última faixa (15,36%) difere um pouco da do dashboard (15,49%, acima de 200).

### 3. Power BI: dashboard

- Modelo com relacionamentos muitos-para-um e medidas em DAX (Total Registros, Total Falhas, Taxa de Falha %).
- Visuais: cartões de KPI, taxa de falha por tipo de produto, taxa de falha por faixa de desgaste e ocorrências por modo de falha.

## Modelo de dados

```mermaid
erDiagram
    dim_tipo_produto ||--o{ leituras : "tipo"
    leituras ||--o{ falhas : "udi"
    dim_modo_falha ||--o{ falhas : "modo"
```

| Tabela | Tipo | Descrição |
|---|---|---|
| `leituras` | Fato | 10.000 linhas, uma por leitura de máquina |
| `falhas` | Fato | Uma linha por registro e modo de falha (um registro pode ter mais de um modo) |
| `dim_tipo_produto` | Dimensão | Tipos de produto (L, M, H) |
| `dim_modo_falha` | Dimensão | Modos de falha (TWF, HDF, PWF, OSF, RNF) |

Relacionamentos: `leituras[tipo]` → `dim_tipo_produto[tipo]`, `falhas[udi]` → `leituras[udi]`, `falhas[modo]` → `dim_modo_falha[modo]`.

## Qualidade dos dados: pontos de atenção

A verificação encontrou duas inconsistências no dataset original, mantidas como estão:

- 9 falhas (`Machine failure = 1`) sem nenhum modo de falha registrado (listadas na consulta Q8).
- 18 registros com modo de falha marcado, mas sem falha.

Por isso a tabela `falhas` do Python/Power BI tem 373 linhas, mais que as 339 falhas. No SQL Server, a tabela `falhas` considera só os registros com falha (355 linhas), para bater com as 339 falhas do dashboard.

## Como reproduzir

1. Instale o Python 3 com Pandas (`pip install pandas`).
2. Na pasta do projeto: `python python/limpeza.py` (gera `dados_tratados/`).
3. No SSMS, abra `sql/01_criar_banco.sql`, ajuste o caminho da variável `@caminho_csv` (ex.: `C:\dados\ai4i2020.csv`) e execute. Depois execute `sql/02_consultas.sql`.
4. Abra `dashboard_manutencao.pbix` no Power BI Desktop.

## Estrutura do repositório

```
dados_originais/          # CSV original do UCI
dados_tratados/           # CSVs gerados pelo Python
python/                   # limpeza.py
sql/                      # 01_criar_banco.sql e 02_consultas.sql
dashboard_manutencao.pbix # dashboard do Power BI
dashboard_manutencao.pdf  # dashboard em PDF
dashboard.png             # imagem do dashboard
README.md
```

## Próximos passos

- Treinar um modelo de classificação (por exemplo, Random Forest) para prever falhas a partir das leituras dos sensores.
- Tratar o desbalanceamento da base (apenas 3,39% de falhas) ao avaliar o modelo.
- Publicar o dashboard no Power BI Service.

## Ferramentas

Python, Pandas, SQL Server 2019, T-SQL, SSMS e Power BI Desktop.

## Fonte dos dados
