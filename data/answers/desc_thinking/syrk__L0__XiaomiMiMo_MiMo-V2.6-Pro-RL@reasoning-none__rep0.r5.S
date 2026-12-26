.globl syrk
.text

/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * SysV: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
 *
 * Semantics: for each (i,j) with j <= i:
 *   C[i,j] = beta * C[i,j] + alpha * sum_{k=0..m-1} A[i,k]*A[j,k]
 */
syrk:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r8          /* r8  = n   */
    movq %rsi, %r9          /* r9  = m   */
    movq %rdx, %r14         /* r14 = C   */
    movq %rcx, %r15         /* r15 = A   */

    vmovapd %xmm0, %xmm5    /* xmm5 = alpha */
    vmovapd %xmm1, %xmm6    /* xmm6 = beta  */

    xorq %rbx, %rbx         /* i = 0 */

.L_i:
    cmpq %r8, %rbx
    jge .L_done

    /* rbp = &A[i, 0] = A + i*m*8 */
    movq %rbx, %rax
    imulq %r9, %rax
    leaq (%r15,%rax,8), %rbp

    /* r12 = &C[i, 0] = C + i*n*8 */
    movq %rbx, %rax
    imulq %r8, %rax
    leaq (%r14,%rax,8), %r12

    xorq %r13, %r13         /* j = 0 */

.L_j:
    cmpq %rbx, %r13
    jg .L_next_i

    /* rax = &C[i, j] */
    leaq (%r12,%r13,8), %rax

    /* rsi = &A[j, 0] = A + j*m*8 */
    movq %r13, %rsi
    imulq %r9, %rsi
    leaq (%r15,%rsi,8), %rsi

    /* xmm3 = beta * C[i,j]   (keep for later) */
    vmovsd (%rax), %xmm3
    vmulsd %xmm6, %xmm3, %xmm3

    /* ymm0 accumulator = 0 */
    vpxor %ymm0, %ymm0, %ymm0

    xorq %rcx, %rcx         /* k = 0 */
    movq %r9, %rdx          /* rem = m */

.L_dot_vec:
    cmpq $4, %rdx
    jl .L_dot_sca

    vmovupd (%rbp,%rcx,8), %ymm4       /* A[i, k:k+4] */
    vmovupd (%rsi,%rcx,8), %ymm7       /* A[j, k:k+4] */
    vmulpd %ymm7, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    addq $4, %rcx
    subq $4, %rdx
    jmp .L_dot_vec

.L_dot_sca:
    testq %rdx, %rdx
    jz .L_dot_red

    vmovsd (%rbp,%rcx,8), %xmm4
    vmulsd (%rsi,%rcx,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0

    addq $1, %rcx
    decq %rdx
    jmp .L_dot_sca

.L_dot_red:
    /* Reduce ymm0 (4 doubles) into xmm0[0] via memory arithmetic.
       This is done once per (i,j) pair, so cost is negligible. */
    subq $32, %rsp
    vmovupd %ymm0, (%rsp)
    vmovsd (%rsp), %xmm0
    vaddsd 8(%rsp), %xmm0, %xmm0
    vaddsd 16(%rsp), %xmm0, %xmm0
    vaddsd 24(%rsp), %xmm0, %xmm0
    addq $32, %rsp

    /* C[i,j] = beta*C_old + alpha*acc */
    vmulsd %xmm5, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%rax)

    incq %r13
    jmp .L_j

.L_next_i:
    incq %rbx
    jmp .L_i

.L_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
