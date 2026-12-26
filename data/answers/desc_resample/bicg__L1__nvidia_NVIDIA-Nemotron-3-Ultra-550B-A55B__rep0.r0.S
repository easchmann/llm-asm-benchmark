/* bicg.S - x86-64 AVX2 implementation of bicg kernel */
#include <linux/asm.h>

/* 
 * void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
 * 
 * A is n x m row-major: A[i*m + j]
 * s, p have m elements; q, r have n elements.
 * s and q are outputs.
 */
.section .text
.balign 32
.globl bicg
.type bicg, @function

bicg:
    /* Load 7th argument (r) before pushing callee-saved registers */
    movq    8(%rsp), %r10          /* r10 = r */

    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     * %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p, %r10 = r
     */

    /* Compute row_stride = m * 8 (bytes) */
    leaq    (%rdi,%rdi,8), %r11    /* %r11 = m*8? Wait: m*8 = m*8, but lea (rdi, rdi, 8) = rdi + 8*rdi = 9*m. Wrong. */
    /* Correct: row_stride = m * 8 */
    movq    %rdi, %r11
    salq    $3, %r11               /* %r11 = m * 8 */

    /* m_vec = m / 4 (number of 4-double vectors) */
    movq    %rdi, %rbx
    shrq    $2, %rbx               /* %rbx = m_vec */

    /* m_tail = m & 3 */
    movq    %rdi, %r12
    andq    $3, %r12               /* %r12 = m_tail */

    /* Initialize s[0..m-1] = 0 using vector stores */
    vxorpd  %ymm0, %ymm0, %ymm0    /* ymm0 = 0 */
    movq    %rcx, %rax             /* %rax = s pointer */
    movq    %rbx, %r13             /* %r13 = m_vec counter */
    testq   %r13, %r13
    jz      2f                     /* skip vector loop if m_vec == 0 */
1:
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %r13
    jnz     1b
2:
    /* Tail zeroing */
    movq    %r12, %r13             /* %r13 = m_tail */
    testq   %r13, %r13
    jz      3f
    /* %rax already at correct position */
3:
    vmovq   %xmm0, (%rax)          /* store 8 bytes zero */
    addq    $8, %rax
    decq    %r13
    jnz     3b

3:
    /* Outer loop over rows i = 0..n-1 */
    xorq    %rax, %rax             /* i = 0 */
    movq    %rdx, %rdi             /* %rdi = A_row pointer (starts at A) */
    /* %rsi = n, %r11 = row_stride, %rbx = m_vec, %r12 = m_tail */
    /* %rcx = s base, %r8 = q base, %r9 = p base, %r10 = r base */

.outer_loop:
    /* Broadcast r[i] to ymm1 */
    vmovsd  (%r10,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1      /* ymm1 = r[i] */

    /* Compute q[i] = dot(A_row, p) */
    vxorpd  %ymm2, %ymm2, %ymm2    /* ymm2 = vector accumulator */
    vxorpd  %xmm5, %xmm5, %xmm5    /* xmm5 = scalar tail accumulator */

    /* Vector loop for dot product */
    movq    %rbx, %r13             /* %r13 = m_vec */
    movq    %rdi, %r14             /* %r14 = A pointer */
    movq    %r9, %r15              /* %r15 = p pointer */
    testq   %r13, %r13
    jz      .dot_tail
.dot_vec_loop:
    vmovupd (%r14), %ymm3          /* load A[i][j..j+3] */
    vmovupd (%r15), %ymm4          /* load p[j..j+3] */
    vmulpd  %ymm4, %ymm3, %ymm3    /* ymm3 = A * p */
    vaddpd  %ymm3, %ymm2, %ymm2    /* ymm2 += ymm3 */
    addq    $32, %r14
    addq    $32, %r15
    decq    %r13
    jnz     .dot_vec_loop

.dot_tail:
    /* Tail loop for dot product */
    movq    %r12, %r13             /* %r13 = m_tail */
    testq   %r13, %r13
    jz      .dot_hsum
.dot_tail_loop:
    vmovsd  (%r14), %xmm3
    vmovsd  (%r15), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    addq    $8, %r14
    addq    $8, %r15
    decq    %r13
    jnz     .dot_tail_loop

.dot_hsum:
    /* Horizontal sum of ymm2 */
    vextractf128 $1, %ymm2, %xmm3  /* high 128 bits */
    vaddpd  %xmm3, %xmm2, %xmm2    /* add high to low */
    vhaddpd %xmm2, %xmm2, %xmm2    /* horizontal add: xmm2 = [sum0+sum1, sum0+sum1] */
    vaddsd  %xmm5, %xmm2, %xmm2    /* add tail accumulator */
    vmovsd  %xmm2, (%r8,%rax,8)    /* store q[i] */

    /* Update s: s[j] += r[i] * A[i][j] */
    /* Vector loop */
    movq    %rbx, %r13             /* %r13 = m_vec */
    movq    %rdi, %r14             /* %r14 = A pointer */
    movq    %rcx, %r15             /* %r15 = s pointer */
    testq   %r13, %r13
    jz      .s_tail
.s_vec_loop:
    vmovupd (%r14), %ymm3          /* load A */
    vmulpd  %ymm1, %ymm3, %ymm3    /* ymm3 = A * r[i] */
    vmovupd (%r15), %ymm4          /* load s */
    vaddpd  %ymm3, %ymm4, %ymm4    /* ymm4 = s + r[i]*A */
    vmovupd %ymm4, (%r15)          /* store s */
    addq    $32, %r14
    addq    $32, %r15
    decq    %r13
    jnz     .s_vec_loop

.s_tail:
    /* Tail loop for s update */
    movq    %r12, %r13             /* %r13 = m_tail */
    testq   %r13, %r13
    jz      .next_row
.s_tail_loop:
    vmovsd  (%r14), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3    /* xmm3 = A * r[i] */
    vaddsd  (%r15), %xmm3, %xmm3   /* xmm3 += s */
    vmovsd  %xmm3, (%r15)          /* store s */
    addq    $8, %r14
    addq    $8, %r15
    decq    %r13
    jnz     .s_tail_loop

.next_row:
    /* Advance to next row */
    addq    %r11, %rdi             /* A_row += row_stride */
    incq    %rax                   /* i++ */
    cmpq    %rsi, %rax
    jl      .outer_loop

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size bicg, .-bicg
