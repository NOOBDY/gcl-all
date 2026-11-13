{-# LANGUAGE DataKinds #-}
{-# LANGUAGE OverloadedStrings #-}

module Syntax.Parser.Program where

import GCL.Range (R (..))
import Syntax.Common.Types (Name)
import qualified Syntax.Concrete.Types as C
import Syntax.Parser.Basics
import Syntax.Parser.Definition
import Syntax.Parser.Lexer (Tok (..))
import Syntax.Parser.Stmt
import Syntax.Parser.Token
import Syntax.Parser.Types
import Syntax.Parser.Util
import Text.Megaparsec hiding
  ( ParseError,
    Pos,
    State,
    Token,
    parse,
    tokens,
  )
import Prelude hiding
  ( EQ,
    GT,
    LT,
    Ordering,
    lookup,
  )

--------------------------------------------------------------------------------
-- Program
--------------------------------------------------------------------------------

data Construct
  = Definition C.DefinitionBlock
  | Declaration C.Declaration
  | Procedure C.Procedure
  | Statement C.Stmt
  | Pragma C.Pragma

program :: Parser C.Program
program = do
  mixed <-
    sepByAlignmentOrSemi
      ( choice
          [ Declaration <$> declaration <?> "declaration",
            Definition <$> definitionBlock <?> "definition block",
            Procedure <$> procedure <?> "procedure block",
            Statement <$> statement program,
            Pragma <$> pragma <?> "pragma block"
          ]
      )

  let (defns, decls, procs, stmts, blocks) =
        foldr
          ( \c (defns', decls', procs', stmts', prags') ->
              case c of
                Definition defn -> (defn : defns', decls', procs', stmts', prags')
                Declaration decl -> (defns', decl : decls', procs', stmts', prags')
                Procedure proc -> (defns', decls', proc : procs', stmts', prags')
                Statement stmt -> (defns', decls', procs', stmt : stmts', prags')
                Pragma prag -> (defns', decls', procs', stmts', prag : prags')
          )
          ([], [], [], [], [])
          mixed

  return $ C.Program defns decls procs stmts blocks

--------------------------------------------------------------------------------
-- Declaration
--------------------------------------------------------------------------------

declaration :: Parser C.Declaration
declaration = choice [constDecl, varDecl] <?> "declaration"

constDecl :: Parser C.Declaration
constDecl = C.ConstDecl <$> tokenConst <*> declType identifier

varDecl :: Parser C.Declaration
varDecl = C.VarDecl <$> tokenVar <*> declType identifier

-- `n : type` | `n : type { expr }`
declType :: Parser Name -> Parser C.DeclType
declType name = C.DeclType <$> declBase name <*> optional declProp

procedure :: Parser C.Procedure
procedure =
  C.Procedure
    <$> tokenProc
    <*> identifier
    <*> procParam
    <*> declProp
    <*> tokenBlockOpen
    <*> program
    <*> tokenBlockClose
    <*> declProp

procParam :: Parser C.ProcParam
procParam = C.ProcParam <$> tokenParenOpen <*> sepByComma procDecl <*> tokenParenClose

procDecl :: Parser C.ProcDecl
procDecl = choice [pVarDecl, pValueDecl] <?> "procedure declaration"

pVarDecl :: Parser C.ProcDecl
pVarDecl = C.PVarDecl <$> tokenVar <*> declBase identifier

pValueDecl :: Parser C.ProcDecl
pValueDecl = C.PValueDecl <$> tokenValue <*> declBase identifier

pragma :: Parser C.Pragma
pragma =
  C.Pragma
    <$> tokenPragmaOpen
    <*> try proofBlock
    <*> tokenPragmaClose

proofBlock :: Parser C.PragmaContent
proofBlock = C.Proof <$> proof <*> tokenProofSep <*> proofText
  where
    proof = takeWhileP (Just "proof") notTokProofSep

    notTokProofSep (R _ TokProofSep) = False
    notTokProofSep _ = True

    proofText = takeWhileP (Just "proof text") notTokPragmaClose

notTokPragmaClose :: R Tok -> Bool
notTokPragmaClose (R _ TokPragmaClose) = False
notTokPragmaClose _ = True
