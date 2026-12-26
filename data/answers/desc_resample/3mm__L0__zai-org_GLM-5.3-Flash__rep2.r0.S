# mm3: E = A*B, F = C*D, G = E*F  (x86-64 Linux, GNU as, AT&T syntax)
    .text
    .globl mm3
    .type  mm3, @function

# ---------------------------------------------------------------------------
# Macro MMUL: OUT = X * Y
#   X : rows x inner (row-major), Y : inner x cols (row-major),
#   OUT: rows x cols  (row-major), all doubles.
# Register contract (set up before macro):
#   %r10 = rows (countdown)     %rbx = cols
#   %r11 = inner                %r12 = OUT base
#   %r13 = Y base               %r14 = X base
# For each row i the output row is processed in 4-wide AVX column blocks:
# the 4-wide accumulator lives in %ymm0 across the k loop, with
# A[i][k] broadcast.  Leftover (cols & 3) columns are done scalar.
# ---------------------------------------------------------------------------
.macro MMUL
.Lmmi\@:
    # ---- zero the current output row -------------------------------------
    mov    %r12, %rdi
    mov    %rbx, %rsi
    vxorps %ymm0, %ymm0, %ymm0
.Lmmzv\@:
    cmp    $4, %rsi
    jb     .Lmmzs\@
    vmovupd %ymm0, (%rdi)
    add    $32, %rdi
    sub    $4, %rsi
    jmp    .Lmmzv\@
.Lmmzs\@:
    test   %rsi, %rsi
    jz     .Lmmzdone\@
.Lmmzq\@:
    movq   $0, (%rdi)
    add    $8, %rdi
    sub    $1, %rsi
    jnz    .Lmmzq\@
.Lmmzdone\@:

    mov    %r14, %r8                # X row base (fixed, k-indexed)

    # ---- 4-wide column blocks --------------------------------------------
    mov    %rbx, %r9
    shr    $2, %r9                  # number of full blocks
    test   %r9, %r9
    jz     .Lmmtail\@
.Lmmb\@:
    vxorps %ymm0, %ymm0, %ymm0      # accumulator for this block
    mov    %rbx, %rax
    shr    $2, %rax
    sub    %r9, %rax                # block index
    shl    $5, %rax                 # byte offset of block start
    lea    (%r13,%rax,1), %rcx      # &Y[0][4*blk]
    mov    %r11, %rdx
.Lmmk\@:
    sub    $1, %rdx                 # k = inner-1 .. 0
    vbroadcastsd (%r8,%rdx,8), %ymm2
    vmulpd (%rcx), %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    lea    (%rcx,%rbx,8), %rcx      # next Y row
    jnz    .Lmmk\@
    vmovupd %ymm0, (%rdi)
    add    $32, %rdi
    sub    $1, %r9
    jnz    .Lmmb\@

.Lmmtail\@:
    # ---- remaining (cols & 3) columns, scalar -----------------------------
    mov    %rbx, %rax
    and    $-4, %rax
    shl    $3, %rax                 # byte offset of tail start
    mov    %rbx, %r9
    and    $3, %r9
    test   %r9, %r9
    jz     .Lmmadv\@
    mov    %r13, %rcx
    add    %rax, %rcx               # &Y[0][jbase]
    lea    (%r12,%rax,1), %rdi      # out row tail start (row already zeroed)
    mov    %r11, %rdx
.Lmmtk\@:
    sub    $1, %rdx                 # k = inner-1 .. 0
    vmovsd (%r8,%rdx,8), %xmm2      # X[i][k]
    mov    %rbx, %rsi
    and    $3, %rsi
.Lmmtj\@:
    vmulsd (%rcx), %xmm2, %xmm3     # X[i][k] * Y[k][j]
    vaddsd (%rdi), %xmm3, %xmm3     # += accumulator
    vmovsd %xmm3, (%rdi)
    add    $8, %rdi
    add    $8, %rcx
    sub    $1, %rsi
    jnz    .Lmmtj\@
    add    %rax, %rcx               # rcx -> next Y row tail start
    lea    (%r12,%rax,1), %rdi      # reset out pointer
    test   %rdx, %rdx
    jnz    .Lmmtk\@
.Lmmadv\@:
    lea    (%r12,%rbx,8), %r12      # next output row
    lea    (%r14,%r11,8), %r14      # next X row
    sub    $1, %r10
    jnz    .Lmmi\@
.endm

# ---------------------------------------------------------------------------
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
# ---------------------------------------------------------------------------
mm3:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $64, %rsp

    # spill sizes and E base (stack args stay reachable via %rbp)
    mov    %rdi, -8(%rbp)           # ni
    mov    %rsi, -16(%rbp)          # nj
    mov    %rdx, -24(%rbp)          # nk
    mov    %rcx, -32(%rbp)          # nl
    mov    %r8,  -40(%rbp)          # nm
    mov    %r9,  -48(%rbp)          # E

    # ---- E(ni x nj) = A(ni x nk) * B(nk x nj) ------------------------------
    mov    -8(%rbp),  %r10          # rows = ni
    mov    -16(%rbp), %rbx          # cols = nj
    mov    -24(%rbp), %r11          # inner = nk
    mov    -48(%rbp), %r12          # OUT = E
    mov    24(%rbp),  %r13          # Y = B       (1st stack arg)
    mov    16(%rbp),  %r14          # X = A
    MMUL

    # ---- F(nj x nl) = C(nj x nm) * D(nm x nl) ------------------------------
    mov    -16(%rbp), %r10          # rows = nj
    mov    -32(%rbp), %rbx          # cols = nl
    mov    -40(%rbp), %r11          # inner = nm
    mov    32(%rbp),  %r12          # OUT = F     (3rd stack arg)
    mov    48(%rbp),  %r13          # Y = D       (5th stack arg)
    mov    40(%rbp),  %r14          # X = C       (4th stack arg)
    MMUL

    # ---- G(ni x nl) = E(ni x nj) * F(nj x nl) ------------------------------
    mov    -8(%rbp),  %r10          # rows = ni
    mov    -32(%rbp), %rbx          # cols = nl
    mov    -16(%rbp), %r11          # inner = nj
    mov    56(%rbp),  %r12          # OUT = G     (6th stack arg)
    mov    32(%rbp),  %r13          # Y = F
    mov    -48(%rbp), %r14          # X = E
    MMUL

    add    $64, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
