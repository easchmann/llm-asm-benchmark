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

trmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10

    /* r11 = n */
    movq    %rdi, %r11
    /* r14 = L pointer (current row start) */
    movq    %rsi, %r14
    /* r15 = x base */
    movq    %rdx, %r15
    /* r12 = y pointer (current element) */
    movq    %rcx, %r12
    /* r10 = row stride in bytes = n * 8 */
    movq    %rdi, %r10
    salq    $3, %r10

    /* r13 = i (outer loop index), starts at 0 */
    xorq    %r13, %r13

.L_outer:
    cmpq    %r11, %r13
    je      .L_done_outer

    /* count = i + 1 */
    movq    %r13, %rax
    addq    $1, %rax

    /* Zero accumulator ymm0 using VXORPS with itself */
    vxorps  %ymm0, %ymm0, %ymm0

    /* Inner pointers: %rbx = L row ptr, %rsi = x ptr */
    movq    %r14, %rbx    /* rbx = L current row start */
    movq    %r15, %rsi    /* rsi = x current pointer (starts at x base) */

    /* Main vector loop: 4 doubles at a time */
.L_inner_vec:
    cmpq    $4, %rax
    jl      .L_inner_tail

    vmovapd (%rbx),   %ymm1
    vmovapd (%rsi),   %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rbx
    addq    $32, %rsi
    subq    $4, %rax
    jmp     .L_inner_vec

.L_inner_tail:
    testq   %rax, %rax
    jz      .L_inner_done

    /* Handle 1, 2, or 3 remaining elements */
    cmpq    $2, %rax
    jb      .L_tail_1

    /* Process 2 elements */
    movapd  (%rbx), %xmm3
    movapd  (%rsi), %xmm4
    mulpd   %xmm4,  %xmm3
    /* Add xmm3 to lower 128 bits of ymm0 */
    vextractf128 $0, %ymm0, %xmm5
    vaddpd    %xmm3, %xmm5, %xmm5
    vinsertf128 $0, %xmm5, %ymm0, %ymm0
    addq      $16, %rbx
    addq      $16, %rsi
    subq      $2, %rax
    testq     %rax, %rax
    jz        .L_inner_done

.L_tail_1:
    /* Process 1 element */
    movsd   (%rbx), %xmm6
    movsd   (%rsi), %xmm7
    mulsd   %xmm7,  %xmm6
    /* Add to low element of ymm0 */
    vextractf128 $0, %ymm0, %xmm8
    vaddsd    %xmm6, %xmm8, %xmm8
    vinsertf128 $0, %xmm8, %ymm0, %ymm0

.L_inner_done:
    /* Reduce ymm0 to scalar */
    vextractf128 $1, %ymm0, %xmm9
    vextractf128 $0, %ymm0, %xmm10
    vaddpd    %xmm9, %xmm10, %xmm10
    /* Combine upper and lower double of xmm10 */
    movhlps   %xmm10, %xmm9
    vaddsd    %xmm9, %xmm10, %xmm10

    /* Store to y[i] */
    movsd     %xmm10, (%r12)
    addq      $8, %r12

    /* Update for next row */
    addq      %r10, %r14    /* r14 += n*8 */
    addq      $1, %r13      /* i++ */
    jmp       .L_outer

.L_done_outer:
    vzeroall
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmv, .-trmv
