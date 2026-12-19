{
  description = "Reusable developer environment templates (pure flake, no --impure needed)";

  outputs = _: {
    templates = {
      python-uv = {
        path = ./python-uv;
        description = "Python project powered by uv (managed Python + ruff + direnv)";
      };
      node-ts = {
        path = ./node-ts;
        description = "Node.js / TypeScript project with pnpm and bun";
      };
      rust = {
        path = ./rust;
        description = "Rust project with cargo, clippy, rustfmt, and rust-analyzer";
      };
      go = {
        path = ./go;
        description = "Go project with gopls and gotools";
      };
      cpp = {
        path = ./cpp;
        description = "C/C++ project with gcc, clangd, cmake, ninja, and gdb";
      };
    };
  };
}
