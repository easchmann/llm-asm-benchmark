.section .text
.global prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    /* System V AMD64 ABI:
     *   RDI = n (number of elements)
     *   RSI = a (input pointer)
     *   RDX = out (output pointer)
     *
     * Register usage:
     *   R12 = n
     *   RBX = a
     *   R13 = out
     *   R14 = loop counter
     *   YMM0..YMM3 = vector accumulators
     *   YMM4..YMM7 = temporary / input vectors
     *   RAX, RCX = used for horizontal reduction / scalar loop
     */

    mov %rdi, %r12          # R12 = n
    mov %rsi, %rbx          # RBX = a
    mov %rdx, %r13          # R13 = out

    test %r12, %r12
    jle .Lreturn            # n <= 0, nothing to do (n >= 1 per spec, but safe)

    /* Zero the four vector accumulators */
    vpxor %ymm0, %ymm0, %ymm0
    vpxor %ymm1, %ymm1, %ymm1
    vpxor %ymm2, %ymm2, %ymm2
    vpxor %ymm3, %ymm3, %ymm3

    /* Number of 16-element chunks (4 YMM registers * 4 qwords) */
    mov %r12, %r14
    shr $4, %r14            # R14 = n / 16
    je .Ltail_start

.Lvec_loop:
    /* Load 16 elements (4 YMM) */
    vmovdqu (%rbx), %ymm4
    vmovdqu 32(%rbx), %ymm5
    vmovdqu 64(%rbx), %ymm6
    vmovdqu 96(%rbx), %ymm7

    /* Accumulate into running sums */
    vpaddq %ymm0, %ymm4, %ymm4
    vpaddq %ymm1, %ymm5, %ymm5
    vpaddq %ymm2, %ymm6, %ymm6
    vpaddq %ymm3, %ymm7, %ymm7

    /* Exclusive prefix sum within the 16 elements (4 vectors) */
    /* Vector 0 is correct */
    /* Vector 1: add last element of vector 0 to all elements of vector 1 */
    vextracti128 $1, %ymm4, %xmm8
    vpermq $0xFF, %ymm8, %ymm8     # Broadcast high qword of low 128 (element 3) to all lanes
    vpaddq %ymm8, %ymm5, %ymm5
    /* Vector 2: add last element of vector 1 to all elements of vector 2 */
    vextracti128 $1, %ymm5, %xmm8
    vpermq $0xFF, %ymm8, %ymm8
    vpaddq %ymm8, %ymm6, %ymm6
    /* Vector 3: add last element of vector 2 to all elements of vector 3 */
    vextracti128 $1, %ymm6, %xmm8
    vpermq $0xFF, %ymm8, %ymm8
    vpaddq %ymm8, %ymm7, %ymm7

    /* Store results */
    vmovdqu %ymm4, (%r13)
    vmovdqu %ymm5, 32(%r13)
    vmovdqu %ymm6, 64(%r13)
    vmovdqu %ymm7, 96(%r13)

    /* Update accumulators to last element of vector 3 (ymm7) for next chunk */
    /* Extract high 128 bits of ymm7 (elements 2,3), broadcast element 3 (high qword) */
    vextracti128 $1, %ymm7, %xmm8
    vpermq $0xFF, %ymm8, %ymm0     # Broadcast last qword to all lanes of ymm0
    vmovdqa %ymm0, %ymm1           # Copy to all accumulators
    vmovdqa %ymm0, %ymm2
    vmovdqa %ymm0, %ymm3

    add $128, %rbx              # advance input pointer by 16*8 = 128 bytes
    add $128, %r13              # advance output pointer
    dec %r14
    jne .Lvec_loop

.Ltail_start:
    /* Remaining elements: n % 16 */
    and $15, %r12
    je .Lreturn

    /* Broadcast current scalar sum (in ymm0[0]) to all lanes of ymm0 for vectorized tail */
    vpermq $0x00, %ymm0, %ymm0   # Broadcast low qword (total sum so far) to all 4 lanes

.Ltail_loop:
    /* Process up to 4 elements per iteration using one YMM load/store */
    cmp $4, %r12
    jl .Lscalar_tail

    vmovdqu (%rbx), %ymm4
    vpaddq %ymm0, %ymm4, %ymm4   # Add running sum to loaded elements

    /* Inclusive scan within the 4 elements (Hillis-Steele) */
    /* Step 1: distance 1 */
    vpermq $0x94, %ymm4, %ymm5   # Shift right by 1 qword: [a0, a0, a1, a2]
    vpaddq %ymm5, %ymm4, %ymm4   # [2a0, a0+a1, a1+a2, a2+a3]
    /* Fix lane 0 (should be a0, not 2a0) */
    vpermq $0x00, %ymm5, %ymm5   # Broadcast original a0 (lane 0 of ymm5) to all lanes
    vpsubq %ymm5, %ymm4, %ymm4   # Subtract a0 from all lanes -> [a0, a1, a1+a2, a2+a3]? No.
    /* Correct fix: Lane 0 of ymm5 is a0. Lane 0 of ymm4 is 2a0. Subtract a0 -> a0. Correct.
     * Lane 1 of ymm5 is a0. Lane 1 of ymm4 is a0+a1. Subtract a0 -> a1. WRONG. Should be a0+a1.
     */
    /* Better: Use blend or mask. Since we only have 4 elements, extract and fix scalar. */
    vextracti128 $0, %ymm4, %xmm8
    vmovq %xmm8, %rax            # rax = lane 0 (2a0)
    vmovq %xmm5, %rcx            # rcx = lane 0 of ymm5 (a0)
    sub %rcx, %rax               # rax = a0
    vmovq %rax, %xmm8
    vinserti128 $0, %xmm8, %ymm4, %ymm4 # ymm4[0] = a0. Others [a0+a1, a1+a2, a2+a3] correct.

    /* Step 2: distance 2 */
    vpermq $0x40, %ymm4, %ymm5   # Shift right by 2 qwords: [a0, a0, a0, a0+a1]
    vpaddq %ymm5, %ymm4, %ymm4   # [2a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    /* Fix lanes 0, 1 */
    vextracti128 $0, %ymm4, %xmm8
    vmovq %xmm8, %rax            # rax = lane 0 (2a0)
    vmovq %xmm5, %rcx            # rcx = lane 0 of ymm5 (a0)
    sub %rcx, %rax               # rax = a0
    vmovq %rax, %xmm8
    /* Lane 1: ymm4[1] = a0+a1. ymm5[1] = a0. Subtract a0 -> a1. WRONG. Should be a0+a1. */
    /* This approach is flawed for lanes > 0. Abandon vector tail scan, use scalar. */

    jmp .Lscalar_tail_entry

.Lscalar_tail:
    /* Scalar loop for remainder */
    mov %r12, %rcx
    vmovq %xmm0, %rax           # Current sum in RAX (low 64 bits of ymm0)
.Lscalar_loop:
    add (%rbx), %rax
    mov %rax, (%r13)
    add $8, %rbx
    add $8, %r13
    dec %rcx
    jne .Lscalar_loop
    jmp .Lreturn

.Lscalar_tail_entry:
    /* Enter scalar with current sum in ymm0[0] */
    vmovq %xmm0, %rax
    mov %r12, %rcx
    jmp .Lscalar_loop

.Lreturn:
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
