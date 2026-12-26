/* call-id: 913953 */
/* void syrk(long n, long m, double alpha, double beta,
             double *C, const double *A)

   C = alpha*A*A^T + beta*C, lower triangle (j <= i) only.
   C: n x n row-major, A: n x m row-major.

   Register map inside the main loops:
     (%rsp) : n
     rsi : m
     rcx : A base
     r14 : m*8   (A row stride in bytes)
     rbp : n*8   (C row stride in bytes)
     r8  : i
     r10 : A + i*m*8        (row i of A)
     r11 : C + i*n*8        (row i of C)
     rbx : A + j*m*8        (row j of A)
     r12 : A + (j+1)*m*8
     r15 : &C[i*n+j]
     rdx : remaining j-pairs
     rdi : odd-j flag
     rax : moving pointer into row i of A
     r13 : remaining k
     xmm12 : alpha,  xmm13 : beta
*/

    .text
    .globl syrk
    .type   syrk, @function
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    testq   %rdi, %rdi
    jle     .Lret

    movq    %rdi, (%rsp)            /* save n */

    vmovapd %xmm0, %xmm12           /* alpha */
    vmovapd %xmm1, %xmm13           /* beta  */

    movq    %rsi, %r14
    shlq    $3, %r14                /* m*8 */
    movq    %rdi, %rbp
    shlq    $3, %rbp                /* n*8 */

    xorq    %r8, %r8                /* i = 0 */
    movq    %rcx, %r10              /* A row i */
    movq    %rdx, %r11              /* C row i */

/* ---------------------------------------------------------------- */
.Li_loop:
    movq    %rcx, %rbx              /* row j of A, j = 0 */
    movq    %r11, %r15              /* &C[i*n+0]        */

    leaq    1(%r8), %rdx            /* cnt = i+1 */
    movq    %rdx, %rdi
    shrq    $1, %rdx                /* pairs = cnt/2 */
    andq    $1, %rdi                /* odd    = cnt&1 */

    testq   %rdx, %rdx
    je      .Lj_rem

/* ------------------- two columns j, j+1 at once ------------------ */
.Lj_pair:
    leaq    (%rbx,%r14), %r12       /* row j+1 */

    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    vxorpd  %xmm0, %xmm0, %xmm0     /* scalar tail acc, col j   */
    vxorpd  %xmm1, %xmm1, %xmm1     /* scalar tail acc, col j+1 */

    movq    %rsi, %r13              /* k = m */
    movq    %r10, %rax              /* row i of A */

    cmpq    $8, %r13
    jl      .Lp_k4
.Lp_k8:
    vmovupd (%rax), %ymm8
    vmovupd 32(%rax), %ymm9
    vmulpd  (%rbx), %ymm8, %ymm10
    vaddpd  %ymm10, %ymm4, %ymm4
    vmulpd  32(%rbx), %ymm9, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5
    vmulpd  (%r12), %ymm8, %ymm10
    vaddpd  %ymm10, %ymm6, %ymm6
    vmulpd  32(%r12), %ymm9, %ymm11
    vaddpd  %ymm11, %ymm7, %ymm7
    addq    $64, %rax
    addq    $64, %rbx
    addq    $64, %r12
    subq    $8, %r13
    cmpq    $8, %r13
    jge     .Lp_k8

.Lp_k4:
    cmpq    $4, %r13
    jl      .Lp_k1
    vmovupd (%rax), %ymm8
    vmulpd  (%rbx), %ymm8, %ymm10
    vaddpd  %ymm10, %ymm4, %ymm4
    vmulpd  (%r12), %ymm8, %ymm11
    vaddpd  %ymm11, %ymm6, %ymm6
    addq    $32, %rax
    addq    $32, %rbx
    addq    $32, %r12
    subq    $4, %r13

.Lp_k1:
    testq   %r13, %r13
    je      .Lp_kdone
.Lp_k1_loop:
    vmovsd  (%rax), %xmm8
    vmulsd  (%rbx), %xmm8, %xmm10
    vaddsd  %xmm10, %xmm0, %xmm0
    vmulsd  (%r12), %xmm8, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1
    addq    $8, %rax
    addq    $8, %rbx
    addq    $8, %r12
    decq    %r13
    jne     .Lp_k1_loop

.Lp_kdone:
    /* horizontal reduce column j */
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm8
    vaddpd  %xmm8, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm8
    vaddsd  %xmm8, %xmm4, %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4

    /* horizontal reduce column j+1 */
    vaddpd  %ymm7, %ymm6, %ymm6
    vextractf128 $1, %ymm6, %xmm9
    vaddpd  %xmm9, %xmm6, %xmm6
    vunpckhpd %xmm6, %xmm6, %xmm9
    vaddsd  %xmm9, %xmm6, %xmm6
    vaddsd  %xmm1, %xmm6, %xmm6

    /* C[i][j]   = alpha*dot + beta*C[i][j] */
    vmulsd  %xmm12, %xmm4, %xmm4
    vmovsd  (%r15), %xmm8
    vmulsd  %xmm13, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15)

    /* C[i][j+1] = alpha*dot + beta*C[i][j+1] */
    vmulsd  %xmm12, %xmm6, %xmm6
    vmovsd  8(%r15), %xmm9
    vmulsd  %xmm13, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm6, %xmm6
    vmovsd  %xmm6, 8(%r15)

    addq    $16, %r15
    movq    %r12, %rbx              /* row j advances by 2 rows */
    decq    %rdx
    jne     .Lj_pair

/* ------------------------ odd leftover j ------------------------ */
.Lj_rem:
    testq   %rdi, %rdi
    je      .Lj_end

    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %xmm0, %xmm0, %xmm0

    movq    %rsi, %r13
    movq    %r10, %rax

    cmpq    $8, %r13
    jl      .Ls_k4
.Ls_k8:
    vmovupd (%rax), %ymm8
    vmovupd 32(%rax), %ymm9
    vmulpd  (%rbx), %ymm8, %ymm10
    vaddpd  %ymm10, %ymm4, %ymm4
    vmulpd  32(%rbx), %ymm9, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5
    addq    $64, %rax
    addq    $64, %rbx
    subq    $8, %r13
    cmpq    $8, %r13
    jge     .Ls_k8

.Ls_k4:
    cmpq    $4, %r13
    jl      .Ls_k1
    vmovupd (%rax), %ymm8
    vmulpd  (%rbx), %ymm8, %ymm10
    vaddpd  %ymm10, %ymm4, %ymm4
    addq    $32, %rax
    addq    $32, %rbx
    subq    $4, %r13

.Ls_k1:
    testq   %r13, %r13
    je      .Ls_kdone
.Ls_k1_loop:
    vmovsd  (%rax), %xmm8
    vmulsd  (%rbx), %xmm8, %xmm10
    vaddsd  %xmm10, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rbx
    decq    %r13
    jne     .Ls_k1_loop

.Ls_kdone:
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm8
    vaddpd  %xmm8, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm8
    vaddsd  %xmm8, %xmm4, %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4

    vmulsd  %xmm12, %xmm4, %xmm4
    vmovsd  (%r15), %xmm8
    vmulsd  %xmm13, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15)

/* ---------------------------------------------------------------- */
.Lj_end:
    addq    %r14, %r10              /* next row of A */
    addq    %rbp, %r11              /* next row of C */
    incq    %r8
    cmpq    (%rsp), %r8
    jl      .Li_loop

.Lret:
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
