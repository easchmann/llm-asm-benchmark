# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Computes G = (A*B) * (C*D), using E = A*B and F = C*D as scratch.
#
# System V args:
#   ni -> rdi, nj -> rsi, nk -> rdx, nl -> rcx, nm -> r8, E -> r9
#   A, B, F, C, D, G on the stack at 8,16,24,32,40,48(%rsp) on entry
#   (56,64,72,80,88,96(%rsp) after the six register pushes below).
#
# Per-product register usage (macro argument registers p, r, q are
# preserved by the macro):
#   rbx : row index i of X (runs 0 .. p-1)
#   r13 : pointer to row i of X   (advances by 8*q per row)
#   r14 : pointer to row i of Y   (advances by 8*r after each full k-loop)
#   rbp : inner index k (runs 0 .. r-1)
#   r15 : pointer to row k of Z   (starts at Z for each i, advances 8*q)
#   r12 : base pointer of Z
#   r11 : 8*q (row stride of X and of Z)
#   rax, r10 : column index, r10 = q & -4 (vector part length)
#   ymm0 : broadcast of Y[i][k], ymm1/ymm2 : temporaries

    .text
    .globl mm3
    .type mm3, @function

.macro MUL p, r, q, Xsrc, Ysrc, Zsrc
    movq    \q, %r10
    andq    $-4, %r10               # r10 = q & -4 (vector part)
    leaq    (,\q,8), %r11           # r11 = 8*q (row stride of X and Z)
    movq    \Xsrc, %r13             # r13 = X
    movq    \Ysrc, %r14             # r14 = Y
    movq    \Zsrc, %r12             # r12 = Z
    xorl    %ebx, %ebx              # i = 0
100:
    # ---- zero row i of X: vector part ----
    vpxor   %xmm1, %xmm1, %xmm1     # ymm1 = 0
    movq    %r10, %rax
    shlq    $3, %rax                # byte length of vector part
    testq   %rax, %rax
    jz      103f
101:
    subq    $32, %rax
    vmovupd %ymm1, (%r13,%rax)
    jnz     101b
103:
    # ---- zero row i of X: scalar tail ----
    movq    %r10, %rax
102:
    cmpq    \q, %rax
    jae     104f
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     102b
104:
    movq    %r12, %r15              # r15 = row 0 of Z
    xorl    %ebp, %ebp              # k = 0
105:
    # ---- broadcast Y[i][k] ----
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax              # j = 0
    # ---- vector part: X[i][j] += Y[i][k] * Z[k][j] ----
106:
    cmpq    %r10, %rax
    jae     107f
    vmovupd (%r15,%rax,8), %ymm1    # Z[k][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     106b
107:
    # ---- scalar tail ----
    movq    %r10, %rax
108:
    cmpq    \q, %rax
    jae     109f
    vmulsd  (%r15,%rax,8), %xmm0, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     108b
109:
    incq    %rbp                    # k++
    addq    %r11, %r15              # next row of Z
    cmpq    \r, %rbp
    jb      105b
    # k-loop done: r14 stays at row i of Y during the loop;
    # advance it to row i+1 of Y only now (8*r bytes per row).
    leaq    (,\r,8), %rax
    addq    %rax, %r14
    addq    %r11, %r13              # next row of X
    incq    %rbx                    # i++
    cmpq    \p, %rbx
    jb      100b
.endm

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Product 1: E = A * B   (p = ni, r = nk, q = nj)
    MUL     %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    # Product 2: F = C * D   (p = nj, r = nm, q = nl)
    MUL     %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    # Product 3: G = E * F   (p = ni, r = nj, q = nl)
    MUL     %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack, "", @progbits
