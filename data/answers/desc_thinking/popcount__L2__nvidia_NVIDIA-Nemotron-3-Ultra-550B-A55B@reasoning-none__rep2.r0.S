/*
 * x86-64 assembly implementation of popcount
 * Computes population count (number of set bits) for each 64-bit element
 * 
 * void popcount(long n, const unsigned long *a, long *counts)
 * 
 * System V AMD64 calling convention:
 *   rdi = n (count)
 *   rsi = a (input array)
 *   rdx = counts (output array)
 */

.section .text
.globl popcount
.type popcount, @function
popcount:
    /* Save callee-saved registers we'll use */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* 
     * Register assignment:
     * rdi = n (remaining count)
     * rsi = a (input pointer)
     * rdx = counts (output pointer)
     * rbx = loop counter / temp
     * r8-r15 = available for vectorization
     */

    /* Check if we have at least 4 elements for AVX2 path */
    cmpq $4, %rdi
    jl .L_scalar_loop

    /* Align input pointer to 32-byte boundary for optimal AVX2 loads */
    movq %rsi, %rax
    andq $31, %rax
    je .L_aligned_start

    /* Handle misaligned start with scalar until aligned */
    subq %rax, %rdi          /* Adjust remaining count */
    shrq $3, %rax            /* Convert byte offset to element count */
.L_align_loop:
    popcnt (%rsi), %rax
    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rax
    jnz .L_align_loop
    jmp .L_vector_main

.L_aligned_start:
    /* Already aligned, proceed to vector loop */

.L_vector_main:
    /* Main vector loop: process 4 elements per iteration (256-bit = 4x64-bit) */
    /* Check if we have at least 4 elements remaining */
    cmpq $4, %rdi
    jl .L_vector_tail

    /* Load 4x64-bit elements (256 bits) */
    vmovdqu (%rsi), %ymm0
    addq $32, %rsi

    /* VPPOPCNTQ: Population count for packed 64-bit integers (AVX2/VPOPCNTDQ) */
    /* This instruction is part of AVX2 VPOPCNTDQ extension */
    vpopcntq %ymm0, %ymm0

    /* Store 4x64-bit results */
    vmovdqu %ymm0, (%rdx)
    addq $32, %rdx

    subq $4, %rdi
    jmp .L_vector_main

.L_vector_tail:
    /* Handle remaining 1-3 elements with scalar popcnt */
    testq %rdi, %rdi
    jz .L_done

.L_scalar_tail:
    popcnt (%rsi), %rax
    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .L_scalar_tail

.L_done:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.L_scalar_loop:
    /* Scalar fallback for small n (< 4) */
    testq %rdi, %rdi
    jz .L_done
    jmp .L_scalar_tail

.size popcount, .-popcount
