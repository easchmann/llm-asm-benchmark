/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
 *
 * Entry:
 *   %rdi = n
 *   %rsi = a
 *   %rdx = counts
 *
 * For each i in [0, n):
 *   counts[i] = popcount(a[i])
 *
 * We process 4 elements at a time using AVX (YMM) instructions,
 * and handle the remainder (0-3) with scalar code.
 */

    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # %rdi = n, %rsi = a, %rdx = counts
    movq    %rdi, %r12      # r12 = n (remaining)
    movq    %rsi, %r13      # r13 = ptr a
    movq    %rdx, %r14      # r14 = ptr counts

    # Load masks into YMM registers (used for vector popcount)
    # MASK1 = 0x5555555555555555 repeated 4 times
    # MASK2 = 0x3333333333333333 repeated 4 times
    # MASK3 = 0x0F0F0F0F0F0F0F0F repeated 4 times
    # MULT  = 0x0101010101010101 repeated 4 times
    vmovdqa .LC_mask1(%rip), %ymm3
    vmovdqa .LC_mask2(%rip), %ymm4
    vmovdqa .LC_mask3(%rip), %ymm5
    vmovdqa .LC_mult(%rip),  %ymm6

    # Vector loop: process 4 elements at a time
.Lvector_loop:
    cmpq    $4, %r12
    jl      .Lscalar_loop       # If < 4, go to scalar

    # Load 4 x unsigned long (256 bits) from a
    vmovdqu 0(%r13), %ymm0

    # ---- Compute popcount for 4 x 64-bit integers in %ymm0 ----
    # Step 1: x = x - ((x >> 1) & MASK1)
    vmovdqa %ymm0, %ymm1
    vpsrlq  $1, %ymm1
    vpand   %ymm3, %ymm1        # ymm1 = (x >> 1) & MASK1
    vpsubq  %ymm1, %ymm0        # ymm0 = x - ymm1

    # Step 2: x = (x & MASK2) + ((x >> 2) & MASK2)
    vmovdqa %ymm0, %ymm1
    vpand   %ymm4, %ymm1        # ymm1 = x & MASK2
    vmovdqa %ymm0, %ymm2
    vpsrlq  $2, %ymm2
    vpand   %ymm4, %ymm2        # ymm2 = (x >> 2) & MASK2
    vpaddq  %ymm1, %ymm2        # ymm2 = ymm1 + ymm2 (64-bit add)
    vmovdqa %ymm2, %ymm0

    # Step 3: x = (x + (x >> 4)) & MASK3
    vmovdqa %ymm0, %ymm1
    vpsrlq  $4, %ymm1
    vpaddq  %ymm1, %ymm0        # ymm0 = ymm0 + ymm1
    vpand   %ymm5, %ymm0        # ymm0 = ymm0 & MASK3

    # Step 4: x = (x * MULT) >> 56
    vmulpq  %ymm6, %ymm0        # ymm0 = ymm0 * MULT (64-bit multiply)
    vpsrqq  $56, %ymm0          # ymm0 = ymm0 >> 56 (logical, 64-bit)

    # Store 4 x popcount results to counts
    vmovdqu %ymm0, 0(%r14)

    # Advance pointers and counter
    addq    $32, %r13
    addq    $32, %r14
    subq    $4, %r12
    jmp     .Lvector_loop

    # Scalar loop for remaining 0-3 elements
.Lscalar_loop:
    testq   %r12, %r12
    je      .Ldone

    # Load 8 bytes from a
    movq    0(%r13), %rax

    # Compute popcount of rax using bit-twiddling
    # Use rbx as scratch
    movq    %rax, %rbx
    shrq    $1, %rbx
    andq    $0x5555555555555555, %rbx
    subq    %rbx, %rax

    movq    %rax, %rbx
    andq    $0x3333333333333333, %rbx
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    $0x3333333333333333, %rcx
    addq    %rbx, %rax
    addq    %rcx, %rax

    movq    %rax, %rbx
    shrq    $4, %rbx
    addq    %rbx, %rax
    andq    $0x0F0F0F0F0F0F0F0F, %rax

    movq    $0x0101010101010101, %rbx
    mulq    %rbx
    shrq    $56, %rax

    # Store result
    movq    %rax, 0(%r14)

    # Advance
    addq    $8, %r13
    addq    $8, %r14
    decq    %r12
    jmp     .Lscalar_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount

    .section .rodata
    .align 32
.LC_mask1:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.LC_mask2:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.LC_mask3:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
.LC_mult:
    .quad 0x0101010101010101
    .quad 0x0101010101010101
    .quad 0x0101010101010101
    .quad 0x0101010101010101
