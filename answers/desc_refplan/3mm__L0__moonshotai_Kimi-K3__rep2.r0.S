/*
 * mm3:  E = A*B ; F = C*D ; G = E*F
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * System V AMD64:
 *   ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8, E=r9
 *   A, B, F, C, D, G on the stack (in that order) above the return address.
 * After the 6 pushes below: A=56(%rsp), B=64(%rsp), F=72(%rsp),
 *                           C=80(%rsp), D=88(%rsp), G=96(%rsp).
 */

    .text
    .globl mm3
    .type  mm3, @function

/*
 * Generic  X = Y * Z   (X is p x q, Y is p x rr, Z is rr x q, row-major,
 * 8-byte doubles).  X's old contents are ignored (every row zeroed first).
 *
 * Register use inside the macro:
 *   rbx = i               rbp = k               rax = j
 *   r10 = q & -4          r12 = base of Z
 *   r13 = &X[i][0]        r14 = &Y[i][0]        r15 = &Z[k][0]
 *   ymm0 = broadcast Y[i][k], ymm1/ymm2 = temporaries
 */
.macro MM3_PROD p, rr, q, xx, yy, zz
    movq  \xx, %r13
    movq  \yy, %r14
    movq  \zz, %r12
    movq  \q, %r10
    andq  $-4, %r10                 /* r10 = q & -4 */
    xorl  %ebx, %ebx                /* i = 0 */
.Lmm3_row\@:
    /* zero row i of X */
    vxorpd %ymm1, %ymm1, %ymm1
    xorl  %eax, %eax                /* j = 0 */
.Lmm3_zv\@:
    cmpq  %r10, %rax
    jae   .Lmm3_zs\@
    vmovupd %ymm1, (%r13,%rax,8)
    addq  $4, %rax
    jmp   .Lmm3_zv\@
.Lmm3_zs\@:
    cmpq  \q, %rax
    jae   .Lmm3_zd\@
    vmovsd %xmm1, (%r13,%rax,8)
    incq  %rax
    jmp   .Lmm3_zs\@
.Lmm3_zd\@:
    movq  %r12, %r15                /* r15 = &Z[0][0] */
    xorl  %ebp, %ebp                /* k = 0 */
.Lmm3_k\@:
    cmpq  \rr, %rbp
    jae   .Lmm3_kd\@
    vbroadcastsd (%r14,%rbp,8), %ymm0   /* ymm0 = Y[i][k] */
    xorl  %eax, %eax                /* j = 0 */
.Lmm3_jv\@:
    cmpq  %r10, %rax
    jae   .Lmm3_js\@
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd (%r15,%rax,8), %ymm0, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq  $4, %rax
    jmp   .Lmm3_jv\@
.Lmm3_js\@:
    cmpq  \q, %rax
    jae   .Lmm3_jd\@
    vmovsd (%r13,%rax,8), %xmm1
    vmulsd (%r15,%rax,8), %xmm0, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r13,%rax,8)
    incq  %rax
    jmp   .Lmm3_js\@
.Lmm3_jd\@:
    leaq  (%r15,\q,8), %r15         /* r15 = &Z[k+1][0] */
    incq  %rbp
    jmp   .Lmm3_k\@
.Lmm3_kd\@:
    leaq  (%r13,\q,8), %r13         /* next row of X */
    leaq  (%r14,\rr,8), %r14        /* next row of Y */
    incq  %rbx
    cmpq  \p, %rbx
    jb    .Lmm3_row\@
.endm

mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* E = A * B :  p = ni, rr = nk, q = nj */
    MM3_PROD %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    /* F = C * D :  p = nj, rr = nm, q = nl */
    MM3_PROD %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    /* G = E * F :  p = ni, rr = nj, q = nl */
    MM3_PROD %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    vzeroupper
    ret
    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
