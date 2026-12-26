/* trmv - triangular matrix-vector multiply (lower triangular, row-major L)
 *
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * System V x86-64:
 *   rdi = n
 *   rsi = L
 *   rdx = x
 *   rcx = y
 */

    .text
    .globl trmv
    .type trmv, @function
    .p2align 4

trmv:
    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    /* r11 = n (outer loop bound) */
    movq    %rdi, %r11

    /* r14 = current row pointer in L (starts at L + 0) */
    movq    %rsi, %r14

    /* r15 = x base pointer (constant) */
    movq    %rdx, %r15

    /* r12 = current y pointer (starts at y + 0) */
    movq    %rcx, %r12

    /* r10 = row stride in bytes = n * 8 */
    movq    %rdi, %r10
    salq    $3, %r10

    /* r13 = i (outer loop index), starts at 0 */
    xorq    %r13, %r13

.L_outer:
    cmpq    %r11, %r13
    je      .L_done_outer

    /* count = i + 1, in rax */
    movq    %r13, %rax
    addq    $1, %rax

    /* Zero vector accumulator ymm0 */
    vxorps  %ymm0, %ymm0, %ymm0

    /* rbx = pointer to current row in L */
    movq    %r14, %rbx
    /* rsi = pointer to x (start of current segment) */
    movq    %r15, %rsi

    /* Main vectorized loop: process 4 doubles at a time */
.L_inner_vec:
    cmpq    $4, %rax
    jl      .L_inner_tail

    vmovapd (%rbx),   %ymm1
    vmovapd (%rsi),   %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0   /* ymm0 = ymm0 + ymm1 * ymm2 */

    addq    $32, %rbx
    addq    $32, %rsi
    subq    $4, %rax
    jmp     .L_inner_vec

.L_inner_tail:
    testq   %rax, %rax
    jz      .L_inner_done

    /* Handle remaining 1, 2, or 3 elements */
    cmpq    $3, %rax
    je      .L_tail_3
    cmpq    $2, %rax
    je      .L_tail_2

.L_tail_1:
    /* 1 element remaining */
    vmovsd  (%rbx), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    /* Add to element 0 of ymm0 */
    vextractf128 $0, %ymm0, %xmm3
    vaddsd    %xmm1, %xmm3, %xmm3
    vinsertf128 $0, %xmm3, %ymm0, %ymm0
    jmp       .L_inner_done

.L_tail_2:
    /* 2 elements remaining */
    vmovupd (%rbx), %xmm1
    vmovupd (%rsi), %xmm2
    vmulpd  %xmm2, %xmm1, %xmm1
    /* Add lower 2 doubles to element 0 and 1 of ymm0 */
    vextractf128 $0, %ymm0, %xmm3
    vaddpd    %xmm1, %xmm3, %xmm3
    vinsertf128 $0, %xmm3, %ymm0, %ymm0
    jmp       .L_inner_done

.L_tail_3:
    /* 3 elements remaining: process 2 then 1 */
    /* Process first 2 elements */
    vmovupd (%rbx), %xmm1
    vmovupd (%rsi), %xmm2
    vmulpd  %xmm2, %xmm1, %xmm1
    vextractf128 $0, %ymm0, %xmm3
    vaddpd    %xmm1, %xmm3, %xmm3
    vinsertf128 $0, %xmm3, %ymm0, %ymm0

    addq    $16, %rbx
    addq    $16, %rsi

    /* Process 3rd element */
    vmovsd  (%rbx), %xmm1
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vextractf128 $0, %ymm0, %xmm3
    vaddsd    %xmm1, %xmm3, %xmm3
    vinsertf128 $0, %xmm3, %ymm0, %ymm0

.L_inner_done:
    /* Reduce ymm0 (4 doubles) to scalar */
    /* ymm0 = [d0, d1, d2, d3] */
    /* Move upper 128 bits to xmm1: xmm1 = [d2, d3] */
    vextractf128 $1, %ymm0, %xmm1
    /* Get lower 128 bits: xmm2 = [d0, d1] */
    vextractf128 $0, %ymm0, %xmm2

    /* xmm3 = xmm2 + xmm1 = [d0+d2, d1+d3] */
    vaddpd    %xmm1, %xmm2, %xmm3

    /* Now combine the two doubles in xmm3 */
    /* We want d0+d1+d2+d3 which is (d0+d2) + (d1+d3) */
    /* xmm3 = [d0+d2, d1+d3] */
    /* Swap or shuffle to get [d1+d3, d1+d3] then add to low part */
    shufpd $5, %xmm3, %xmm3, %xmm1   /* xmm1 = [d1+d3, d0+d2] */
    addsd  %xmm1, %xmm3, %xmm3       /* xmm3 low = (d0+d2) + (d1+d3) */

    /* Store scalar result to y[i] */
    movsd   %xmm3, (%r12)
    addq    $8, %r12

    /* Advance to next row */
    addq    %r10, %r14    /* r14 += n*8 */
    addq    $1, %r13      /* i++ */
    jmp     .L_outer

.L_done_outer:
    /* Restore callee-saved registers */
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmv, .-trmv
