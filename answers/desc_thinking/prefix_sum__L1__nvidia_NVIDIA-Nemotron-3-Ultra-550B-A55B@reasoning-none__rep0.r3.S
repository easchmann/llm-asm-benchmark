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
     *   R12 = n (callee-saved)
     *   RBX = a (callee-saved)
     *   R13 = out (callee-saved)
     *   R14 = loop counter (callee-saved)
     *   RBP = frame pointer (callee-saved)
     *   R15 = scratch (callee-saved)
     *   YMM0..YMM3 = vector accumulators
     *   YMM4..YMM7 = temporary / input vectors
     *   RAX, RCX, R8, R9, R10, R11 = caller-saved temporaries
     */

    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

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

    .align 16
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
    vpermq $0xFF, %ymm8, %ymm8     # Broadcast last qword to all lanes of ymm8
    vmovdqa %ymm8, %ymm0           # Copy to all accumulators
    vmovdqa %ymm8, %ymm1
    vmovdqa %ymm8, %ymm2
    vmovdqa %ymm8, %ymm3

    add $128, %rbx              # advance input pointer by 16*8 = 128 bytes
    add $128, %r13              # advance output pointer
    dec %r14
    jne .Lvec_loop

.Ltail_start:
    /* Remaining elements: n % 16 */
    and $15, %r12
    je .Lreturn

    /* Current total sum is in ymm0[0] (low 64 bits of xmm0) */
    vmovq %xmm0, %rax           # Move to scalar register

    /* Scalar loop for remainder */
    mov %r12, %rcx
.Lscalar_loop:
    add (%rbx), %rax
    mov %rax, (%r13)
    add $8, %rbx
    add $8, %r13
    dec %rcx
    jne .Lscalar_loop

.Lreturn:
    vzeroupper
    /* Restore callee-saved registers in reverse order */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size prefix_sum, .-prefix_sum
