"""
limpeza.py - Tratamento e preparacao do dataset AI4I 2020 (UCI).

Etapas:
  1. Leitura do CSV original
  2. Verificacao de qualidade (nulos, duplicatas, tipos, faixas de valores, consistencia)
  3. Padronizacao dos nomes de colunas (snake_case, sem acentos e sem unidades)
  4. Criacao da faixa de desgaste da ferramenta
  5. Separacao em tabelas relacionais (fato e dimensoes)
  6. Exportacao dos CSVs em ../dados_tratados (prontos para o SQL Server)

Uso (a partir da pasta do projeto):
    python python/limpeza.py
"""
from pathlib import Path
import pandas as pd

BASE = Path(__file__).resolve().parent.parent
ENTRADA = BASE / "dados_originais" / "ai4i2020.csv"
SAIDA = BASE / "dados_tratados"
SAIDA.mkdir(exist_ok=True)

MODOS = {
    "TWF": "Desgaste da ferramenta",
    "HDF": "Dissipacao de calor",
    "PWF": "Falha de potencia",
    "OSF": "Sobrecarga",
    "RNF": "Falha aleatoria",
}

# 1. Leitura (utf-8-sig remove o BOM do inicio do arquivo)
df = pd.read_csv(ENTRADA, encoding="utf-8-sig")
print(f"Linhas lidas: {len(df)} | Colunas: {df.shape[1]}")

# 2. Verificacao de qualidade
print("\n--- Qualidade dos dados ---")
print("Valores nulos:", int(df.isna().sum().sum()))
print("Linhas duplicadas:", int(df.duplicated().sum()))
print("UDI duplicado:", int(df["UDI"].duplicated().sum()))
print("Product ID duplicado:", int(df["Product ID"].duplicated().sum()))

# 3. Padronizacao de nomes
df = df.rename(columns={
    "UDI": "udi",
    "Product ID": "product_id",
    "Type": "tipo",
    "Air temperature [K]": "temp_ar_k",
    "Process temperature [K]": "temp_processo_k",
    "Rotational speed [rpm]": "rotacao_rpm",
    "Torque [Nm]": "torque_nm",
    "Tool wear [min]": "desgaste_min",
    "Machine failure": "falha",
})
df["tipo"] = df["tipo"].str.strip().str.upper()
df["product_id"] = df["product_id"].str.strip()

# Validacoes de dominio
assert df["udi"].is_unique, "UDI deveria ser unico"
assert set(df["tipo"].unique()) == {"L", "M", "H"}, "Tipos inesperados"
assert df["falha"].isin([0, 1]).all(), "Coluna falha deve ser 0/1"
assert (df["desgaste_min"] >= 0).all(), "Desgaste negativo"

# Consistencia entre 'falha' e os modos de falha (limitacao conhecida do dataset)
modos = list(MODOS)
falha_sem_modo = int(((df["falha"] == 1) & (df[modos].sum(axis=1) == 0)).sum())
modo_sem_falha = int(((df["falha"] == 0) & (df[modos].sum(axis=1) > 0)).sum())
print(f"Falhas sem nenhum modo registrado: {falha_sem_modo}")
print(f"Registros com modo marcado mas sem falha: {modo_sem_falha}")

# 4. Faixa de desgaste (min)
bins = [-1, 50, 100, 150, 200, float("inf")]
labels = ["0-50", "51-100", "101-150", "151-200", "200+"]
df["faixa_desgaste"] = pd.cut(df["desgaste_min"], bins=bins, labels=labels).astype(str)

# 5. Tabelas relacionais
leituras = df[[
    "udi", "product_id", "tipo", "temp_ar_k", "temp_processo_k",
    "rotacao_rpm", "torque_nm", "desgaste_min", "faixa_desgaste", "falha",
]]

# falhas: uma linha por (registro, modo). Um registro pode ter mais de um modo.
falhas = (
    df[["udi"] + modos]
    .melt(id_vars="udi", var_name="modo", value_name="ocorreu")
    .query("ocorreu == 1")[["udi", "modo"]]
    .sort_values(["udi", "modo"])
    .reset_index(drop=True)
)

dim_tipo_produto = pd.DataFrame({
    "tipo": ["L", "M", "H"],
    "descricao": ["Baixa qualidade", "Media qualidade", "Alta qualidade"],
})
dim_modo_falha = pd.DataFrame({"modo": list(MODOS), "descricao": list(MODOS.values())})

# 6. Exportacao (separador virgula, ponto decimal: padrao aceito pelo BULK INSERT/pandas)
for nome, tabela in {
    "leituras": leituras,
    "falhas": falhas,
    "dim_tipo_produto": dim_tipo_produto,
    "dim_modo_falha": dim_modo_falha,
}.items():
    tabela.to_csv(SAIDA / f"{nome}.csv", index=False, encoding="utf-8")
    print(f"{nome}.csv -> {len(tabela)} linhas")

# Conferencia final com o dashboard do Power BI
total, n_falhas = len(leituras), int(leituras["falha"].sum())
print(f"\nTotal registros: {total} | Total falhas: {n_falhas} | Taxa: {n_falhas / total:.2%}")
