.section .rodata
.align 32
/* Indices for vpermd to broadcast qword 1 (dwords 2,3) to all 4 qwords (8 dwords).
 * Indices: [2, 3, 2, 3, 2, 3, 2, 3] */
indices:
    .long 2, 3, 2, 3, 2, 3, 2, 3

/* Mask for vpand: zero low 128 bits (qwords 0,1), keep high 128 bits (qwords 2,3).
 * Qwords: [0, 0, -1, -1] */
mask_high:
    .quad 0, 0, -1, -1

.section .text
.globl prefix_sum
.type prefix_sum, @function
.align 16
prefix_sum:
    /* System V AMD64 ABI:
     * rdi = n (long)
     * rsi = a (const long*)
     * rdx = out (long*)
     * Return: void
     * Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, ymm0-ymm15
     * Callee-saved: rbx, rbp, r12-r15, rsp
     */

    /* Initialize carry = 0 in rax */
    xorq    %rax, %rax

    /* Vector loop counter: n / 4 */
    movq    %rdi, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Lscalar_loop

    /* Load constants into ymm2 (indices), ymm3 (mask) */
    vmovdqa indices(%rip), %ymm2
    vmovdqa mask_high(%rip), %ymm3

.Lvector_loop:
    /* Load 4 elements (32 bytes) from a */
    vmovdqu (%rsi), %ymm0

    /* Step 1: Add adjacent pairs within 128-bit lanes.
     * ymm0 = [a, b, c, d] -> ymm1 = [0, a, 0, c] (shift left 8 bytes per lane)
     * ymm0 = ymm0 + ymm1 = [a, a+b, c, c+d] */
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    /* Step 2: Broadcast qword 1 (a+b) to all qwords, then mask to high lane only.
     * vpermd with indices [2,3,2,3,2,3,2,3] broadcasts dwords 2,3 (qword 1) to all dwords.
     * Result ymm1 = [a+b, a+b, a+b, a+b] (4 qwords).
     * vpand with mask_high (low 128b zero, high 128b ones) -> ymm1 = [0, 0, a+b, a+b].
     * Add to ymm0: [a, a+b, c, c+d] + [0, 0, a+b, a+b] = [a, a+b, a+b+c, a+b+c+d] */
    vpermd  %ymm2, %ymm0, %ymm1
    vpand   %ymm3, %ymm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    /* Add running carry (in rax) to all elements */
    vpbroadcastq %rax, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    /* Store 4 results to out */
    vmovdqu %ymm0, (%rdx)

    /* Update carry with last element of the chunk (qword index 3).
     * Extract high 128 bits to xmm1, then extract qword 1 (index 1) from xmm1. */
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $1, %xmm1, %rax

    /* Advance pointers and loop */
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvector_loop

.Lscalar_loop:
    /* Handle remaining 0..3 elements */
    movq    %rdi, %r8
    andq    $3, %r8
    testq   %r8, %r8
    jz      .Ldone

.Lscalar_iter:
    movq    (%rsi), %r9       /* load a[i] */
    addq    %r9, %rax         /* carry += a[i] */
    movq    %rax, (%rdx)      /* out[i] = carry */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_iter

.Ldone:
    /* Clean upper YMM state for SSE compatibility */
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
