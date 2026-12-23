.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* Arguments (System V AMD64 ABI):
     * %rdi = n (long)
     * %rsi = a (const long*)
     * %rdx = out (long*)
     */

    testq %rdi, %rdi
    jle .L_done

    /* Save callee-saved registers we modify: rbx, r12, r13, rbp */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13

    movq %rdi, %rbp          /* rbp = n (loop counter) */
    movq %rsi, %r12          /* r12 = a (src pointer) */
    movq %rdx, %r13          /* r13 = out (dst pointer) */

    /* Scalar loop for first element to initialize carry correctly */
    movq (%r12), %rax        /* rax = a[0] */
    movq %rax, (%r13)        /* out[0] = a[0] */
    addq $8, %r12
    addq $8, %r13
    decq %rbp                /* n -= 1 */
    jz .L_done               /* If n was 1, we are done */

    /* Check if we have at least 4 elements for AVX2 loop */
    cmpq $4, %rbp
    jl .L_scalar_loop

    /* --- AVX2 Vectorized Loop (4 elements per iteration) --- */
    /* Broadcast the carry (sum of previous elements) to all lanes of ymm0 */
    vmovq %rax, %xmm0
    vpbroadcastq %xmm0, %ymm0

.L_vec_loop:
    /* Load 4 elements (32 bytes) */
    vmovdqu (%r12), %ymm1

    /* Add carry from previous chunk */
    vpaddq %ymm0, %ymm1, %ymm1

    /* Inclusive Scan (Prefix Sum) within the 4-element vector */
    /* Step 1: stride 1 (add lane i-1 to lane i) */
    vpsllq $1, %ymm1, %ymm2
    vpaddq %ymm1, %ymm2, %ymm1

    /* Step 2: stride 2 (add lane i-2 to lane i) */
    vpsllq $2, %ymm1, %ymm2
    vpaddq %ymm1, %ymm2, %ymm1

    /* Store result */
    vmovdqu %ymm1, (%r13)

    /* Prepare carry for next iteration: 
       Extract the last element (index 3, offset 24 bytes) of ymm1 to all lanes of ymm0. */
    vextracti128 $1, %ymm1, %xmm2
    vpermq $0xFF, %xmm2, %xmm0
    vpbroadcastq %xmm0, %ymm0

    /* Advance pointers */
    addq $32, %r12
    addq $32, %r13
    subq $4, %rbp
    cmpq $4, %rbp
    jge .L_vec_loop

    /* --- Scalar Tail Loop (handles remaining 0, 1, 2, or 3 elements) --- */
    /* Extract the scalar carry value from ymm0 */
    vmovq %xmm0, %rax

.L_scalar_loop:
    testq %rbp, %rbp
    jz .L_done

    movq (%r12), %rcx
    addq %rax, %rcx
    movq %rcx, (%r13)
    movq %rcx, %rax

    addq $8, %r12
    addq $8, %r13
    decq %rbp
    jmp .L_scalar_loop

.L_done:
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size prefix_sum, .-prefix_sum
