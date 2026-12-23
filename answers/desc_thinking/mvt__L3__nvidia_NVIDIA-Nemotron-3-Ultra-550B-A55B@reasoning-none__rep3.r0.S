#include <stddef.h>

.section .text
.balign 16
.globl mvt
.type mvt, @function
mvt:
    /* System V AMD64 calling convention:
     * rdi = n (long)
     * rsi = x1 (double*)
     * rdx = x2 (double*)
     * rcx = y_1 (const double*)
     * r8  = y_2 (const double*)
     * r9  = A (const double*)
     */

    testq %rdi, %rdi
    je .Lreturn

    /* Save callee-saved registers we will modify: rbx, rbp, r12, r13, r14, r15 */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15       /* r15 = n */
    movq %rsi, %rbx       /* rbx = x1 */
    movq %rdx, %rbp       /* rbp = x2 */
    movq %rcx, %r12       /* r12 = y_1 */
    movq %r8, %r13        /* r13 = y_2 */
    movq %r9, %r14        /* r14 = A */

    xorl %esi, %esi       /* rsi = i = 0 */
    .balign 16
.Louter_loop:
    /* Prefetch next row of A and next elements of y_1, y_2 */
    leaq 256(%r14,%rsi,8), %rax
    prefetcht0 (%rax)
    leaq 256(%r12,%rsi,8), %rax
    prefetcht0 (%rax)
    leaq 256(%r13,%rsi,8), %rax
    prefetcht0 (%rax)

    vxorpd %ymm0, %ymm0, %ymm0    /* sum1_vec = 0 */
    vxorpd %ymm1, %ymm1, %ymm1    /* sum2_vec = 0 */

    xorl %edi, %edi               /* rdi = j = 0 */
    .balign 16
.Linner_loop_vec:
    /* Load 4 elements of current row of A: A[i*n + j] */
    vmovupd (%r14,%rsi,8), %ymm2

    /* Load 4 elements of y_1: y_1[j] */
    vmovupd (%r12,%rdi,8), %ymm3

    /* Load 4 elements of column i of A (A[j*n + i]): gather via scalar loads */
    vmovsd (%r14,%rsi,8), %xmm4
    vmovsd 8(%r14,%rsi,8), %xmm5
    vmovsd 16(%r14,%rsi,8), %xmm6
    vmovsd 24(%r14,%rsi,8), %xmm7
    vinsertf128 $1, %xmm5, %ymm4, %ymm4
    vinsertf128 $1, %xmm7, %ymm6, %ymm6
    vperm2f128 $0x20, %ymm4, %ymm6, %ymm4  /* ymm4 = [A[j][i], A[j+1][i], A[j+2][i], A[j+3][i]] */

    /* Load 4 elements of y_2: y_2[j] */
    vmovupd (%r13,%rdi,8), %ymm5

    /* sum1 += A_row * y_1_vec */
    vfmadd231pd %ymm3, %ymm2, %ymm0

    /* sum2 += A_col * y_2_vec */
    vfmadd231pd %ymm5, %ymm4, %ymm1

    addq $4, %rdi
    cmpq %r15, %rdi
    jb .Linner_loop_vec

    /* Horizontal sum of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx,%rsi,8)     /* x1[i] += sum1 */
    vaddsd (%rbx,%rsi,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rbx,%rsi,8)

    /* Horizontal sum of ymm1 -> xmm1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%rbp,%rsi,8)     /* x2[i] += sum2 */
    vaddsd (%rbp,%rsi,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rbp,%rsi,8)

    incq %rsi
    cmpq %r15, %rsi
    jb .Louter_loop

    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx

.Lreturn:
    vzeroupper
    ret

.size mvt, .-mvt
