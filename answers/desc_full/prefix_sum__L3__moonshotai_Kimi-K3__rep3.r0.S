    .text
    .globl prefix_sum
    .type prefix_sum, @function

/* void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * AVX2 main loop processes 4 qwords per iteration:
 *   prefix within the block via log-step shifts/adds,
 *   then the running carry is broadcast and added.
 * Scalar tail handles the remaining 0..3 elements.
 */
prefix_sum:
    xorl    %eax, %eax              /* acc = 0 (running sum) */
    xorl    %ecx, %ecx              /* i = 0 */
    movq    %rdi, %r8
    andq    $-4, %r8                /* n rounded down to multiple of 4 */
    je      .Ltail

.Lvec_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0    /* v = [a0,a1,a2,a3] */

    /* shift left by one qword across the whole 256-bit register */
    vperm2i128 $0x08, %ymm0, %ymm0, %ymm1   /* ymm1 = [0,0,v0,v1] */
    vpalignr $8, %ymm1, %ymm0, %ymm1        /* ymm1 = [0,v0,v1,v2] */
    vpaddq  %ymm1, %ymm0, %ymm0

    /* shift left by two qwords */
    vperm2i128 $0x08, %ymm0, %ymm0, %ymm1   /* ymm1 = [0,0,s0,s1] */
    vpaddq  %ymm1, %ymm0, %ymm0     /* v = 4-element inclusive prefix */

    /* add carry (previous running total) to all four lanes */
    vmovq   %rax, %xmm2
    vpbroadcastq %xmm2, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%rcx,8)

    /* acc = last lane of the block */
    vpermq  $255, %ymm0, %ymm1
    vmovq   %xmm1, %rax

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec_loop

.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
