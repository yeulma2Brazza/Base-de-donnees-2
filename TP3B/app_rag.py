import os

# Import des librairies LangChain
from langchain_community.graphs import Neo4jGraph
from langchain_ollama import ChatOllama
from langchain_community.chains.graph_qa.cypher import GraphCypherQAChain
from langchain_core.prompts import PromptTemplate

# 1. CONFIGURATION DE LA CONNEXION NEO4J
NEO4J_URI = "bolt://localhost:7687"
NEO4J_USERNAME = "neo4j"
NEO4J_PASSWORD = "Yeul242@#"  

print("🔄 Connexion à Neo4j...")
try:
    graph = Neo4jGraph(url=NEO4J_URI, username=NEO4J_USERNAME, password=NEO4J_PASSWORD)
    graph.refresh_schema()
    print("✅ Connexion réussie et schéma chargé !")
    print(graph.schema)
except Exception as e:
    print(f"❌ Erreur de connexion Neo4j : {e}")
    exit()

# 2. CONFIGURATION DU LLM
print("🔄 Chargement de Mistral via Ollama...")
llm = ChatOllama(model="mistral", temperature=0)

# 3. DÉFINITION DU PROMPT
CYPHER_GENERATION_TEMPLATE = """
Task: Generate Cypher statement to query a graph database.
Instructions:
Use only the provided relationship types and properties in the schema.
Schema:
{schema}
Rules:
1. ALWAYS use parentheses for nodes. Ex: (c:Client).
2. ALWAYS return the property 'nom' for nodes, never return IDs.
3. Use OPTIONAL MATCH when looking for potential relationships.
4. When returning multiple results connected to one node, ALWAYS use 'collect(distinct node.nom)' to group them.

Examples:
Question: Qui est le vendeur de Jean Tremblay ?
Cypher: MATCH (c:Client {{nom: "Jean Tremblay"}}) OPTIONAL MATCH (v:Vendeur)-[:CONSEILLE]->(c) RETURN v.nom

Question: Jean Tremblay a-t-il des amis prospects ?
Cypher: MATCH (c:Client {{nom: "Jean Tremblay"}}) OPTIONAL MATCH (c)-[:EST_AMIS_AVEC]->(p:Prospect) RETURN collect(distinct p.nom)

Question: Quels produits intéressent les amis de Jean ?
Cypher: MATCH (c:Client {{nom: "Jean Tremblay"}})-[:EST_AMIS_AVEC]->(p:Prospect) OPTIONAL MATCH (p)-[:S_INTERESSE_A]->(prod:Produit) RETURN p.nom, prod.nom

The question is:
{question}
"""


CYPHER_GENERATION_PROMPT = PromptTemplate(
    input_variables=["schema", "question"],
    template=CYPHER_GENERATION_TEMPLATE
)

# 4. CRÉATION DE LA CHAÎNE RAG
chain = GraphCypherQAChain.from_llm(
    llm=llm,
    graph=graph,
    verbose=True,
    cypher_prompt=CYPHER_GENERATION_PROMPT, 
    allow_dangerous_requests=True
)

# 5. BOUCLE D'INTERACTION
print("\n🤖 SYSTÈME RAG GOFINANCE PRÊT (Tapez 'exit' pour quitter)")
print("---------------------------------------------------------")

while True:
    question = input("\n🗣️ Posez votre question : ")
    
    if question.lower() in ["exit", "quit", "non"]:
        print("Au revoir !")
        break
    
    try:
        response = chain.invoke({"query": question})
        print(f"\n🤖 Réponse : {response['result']}")
        
    except Exception as e:
        print(f"❌ Une erreur est survenue : {e}")
