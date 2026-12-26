.globl syrk
.text
/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * System V: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
 *
 * Semantics (lower triangle j <= i of C):
 *   C[i,j] = beta * C[i,j] + alpha * sum_{k=0..m-1} A[i,k] * A[j,k]
 */
syrk:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r8          /* r8  = n                */
    movq %rsi, %r9          /* r9  = m                */
    movq %rdx, %r14         /* r14 = C                */
    movq %rcx, %r15         /* r15 = A                */

    vmovapd %xmm0, %xmm5    /* xmm5 = alpha           */
    vmovapd %xmm1, %xmm6    /* xmm6 = beta            */

    leaq (,%r9,8), %r10     /* r10 = 8*m  (A row stride) */
    leaq (,%r8,8), %r11     /* r11 = 8*n  (C row stride) */

    xorq %rbx, %rbx         /* i = 0 */

.L_i:
    cmpq %r8, %rbx
    jge .L_done

    /* rbp = &A[i, 0] = A + i*(8*m) */
    movq %rbx, %rax
    imulq %r10, %rax
    leaq (%r15,%rax), %rbp

    /* r12 = &C[i, 0] = C + i*(8*n) */
    movq %rbx, %rax
    imulq %r11, %rax
    leaq (%r14,%rax), %r12

    xorq %r13, %r13         /* j = 0 */

.L_j:
    cmpq %rbx, %r13
    jg .L_next_i            /* if j > i, done with row i */

    /* rax = &C[i, j] */
    leaq (%r12,%r13,8), %rax

    /* xmm3 = beta * C[i,j]  (the scaled old value) */
    vmovsd (%rax), %xmm3
    vmulsd %xmm6, %xmm3, %xmm3

    /* rsi = &A[j, 0] = A + j*(8*m) */
    movq %r13, %rsi
    imulq %r10, %rsi
    leaq (%r15,%rsi), %rsi

    /* acc = 0 */
    vpxor %ymm0, %ymm0, %ymm0

    xorq %rcx, %rcx         /* k = 0 */
    movq %r9, %rdx          /* remaining length = m */

.L_dot_vec:
    cmpq $4, %rdx
    jl .L_dot_sca

    vmovupd (%rbp,%rcx,8), %ymm4        /* A[i, k:k+4]   */
    vmovupd (%rsi,%rcx,8), %ymm7        /* A[j, k:k+4]   */
    vmulpd %ymm7, %ymm4, %ymm4          /* element-wise   */
    vaddpd %ymm4, %ymm0, %ymm0          /* accumulate     */

    addq $4, %rcx
    subq $4, %rdx
    jmp .L_dot_vec

.L_dot_sca:
    testq %rdx, %rdx
    jz .L_dot_red

    vmovsd (%rbp,%rcx,8), %xmm4
    vmulsd (%rsi,%rcx,8), %xmm4, %xmm4
    /* Adds into ymm0[0]; the reduction below sums all lanes
       so the scalar tail values are also picked up. */
    vaddsd %xmm4, %xmm0, %xmm0

    addq $1, %rcx
    subq $1, %rdx
    jmp .L_dot_sca

.L_dot_red:
    /* Horizontal sum of ymm0 -> xmm0[0] */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[0] = sum of all 4 lanes */

    /* C[i,j] = beta*C_old + alpha*acc */
    vmulsd %xmm5, %xmm0, %xmm0      /* xmm0 = alpha * sum           */
    vaddsd %xmm3, %xmm0, %xmm0      /* xmm0 = beta*C_old + alpha*sum */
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
