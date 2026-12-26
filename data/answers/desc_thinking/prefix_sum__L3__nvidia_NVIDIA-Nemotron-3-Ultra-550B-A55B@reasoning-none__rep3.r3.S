.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* Arguments (System V AMD64 ABI):
     * %rdi = n (long)
     * %rsi = a (const long*)
     * %rdx = out (long*)
     */

    /* Handle n <= 0 (though spec says n >= 1) */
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

    /* Check if we have at least 4 elements for AVX2 loop */
    cmpq $4, %rbp
    jl .L_scalar_loop

    /* --- AVX2 Vectorized Loop (4 elements per iteration) --- */
    vxorpd %ymm0, %ymm0, %ymm0   /* ymm0 = carry vector (broadcasted sum of previous chunks) */

.L_vec_loop:
    /* Load 4 elements (32 bytes) */
    vmovdqu (%r12), %ymm1

    /* Add carry from previous chunk */
    vpaddq %ymm0, %ymm1, %ymm1

    /* Inclusive Scan (Prefix Sum) within the 4-element vector (Blelloch style) */
    /* Step 1: Add element i-1 to element i (stride 1) */
    vpsllq $1, %ymm1, %ymm2      /* Shift left by 64 bits (1 element) */
    vpaddq %ymm1, %ymm2, %ymm1

    /* Step 2: Add element i-2 to element i (stride 2) */
    vpsllq $2, %ymm1, %ymm2      /* Shift left by 128 bits (2 elements) */
    vpaddq %ymm1, %ymm2, %ymm1

    /* Step 3: Add element i-4 to element i (stride 4) - not needed for 4 elements, 
       but vpsllq $4 clears the register. We stop at stride 2. 
       Result in ymm1 is now inclusive scan of the chunk + carry. */

    /* Store result */
    vmovdqu %ymm1, (%r13)

    /* Prepare carry for next iteration: 
       Broadcast the last element (index 3, offset 24 bytes) of ymm1 to all lanes of ymm0. */
    vpermq $0xFF, %ymm1, %ymm0   /* 0xFF = 11 11 11 11b -> broadcast qword 3 */

    /* Advance pointers */
    addq $32, %r12               /* a += 4 */
    addq $32, %r13               /* out += 4 */
    subq $4, %rbp                /* n -= 4 */
    cmpq $4, %rbp
    jge .L_vec_loop

    /* --- Scalar Tail Loop (handles remaining 0, 1, 2, or 3 elements) --- */
    /* Extract the scalar carry value (sum of all processed elements) from ymm0 */
    vmovq %xmm0, %rax            /* rax = carry (low 64 bits of ymm0) */

.L_scalar_loop:
    testq %rbp, %rbp
    jz .L_done

    movq (%r12), %rcx            /* Load a[i] */
    addq %rax, %rcx              /* Add running sum */
    movq %rcx, (%r13)            /* Store out[i] */
    movq %rcx, %rax              /* Update running sum */

    addq $8, %r12
    addq $8, %r13
    decq %rbp
    jmp .L_scalar_loop

.L_done:
    /* Restore registers */
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size prefix_sum, .-prefix_sum
