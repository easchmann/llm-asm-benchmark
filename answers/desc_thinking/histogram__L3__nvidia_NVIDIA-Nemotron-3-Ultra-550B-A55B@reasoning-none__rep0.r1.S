#include <immintrin.h>

.text
.global histogram
.type histogram, @function

histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Prologue: Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Zero out hist array: nbins elements
    # Use vectorized stores (AVX2 256-bit = 4 x 64-bit)
    movq    %rdx, %r8             # r8 = nbins
    movq    %rcx, %r9             # r9 = hist
    xorl    %eax, %eax
    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = 0
    vpxor   %ymm1, %ymm1, %ymm1   # ymm1 = 0 (extra for unrolling)
    vpxor   %ymm2, %ymm2, %ymm2   # ymm2 = 0
    vpxor   %ymm3, %ymm3, %ymm3   # ymm3 = 0

    # Store 16 elements per iteration (4 ymm registers)
    movq    %r8, %r10
    shrq    $4, %r10              # r10 = nbins / 16
    testq   %r10, %r10
    jz      .Lzero_remainder_start

.Lzero_loop16:
    vmovdqu %ymm0, (%r9)
    vmovdqu %ymm1, 32(%r9)
    vmovdqu %ymm2, 64(%r9)
    vmovdqu %ymm3, 96(%r9)
    addq    $128, %r9
    decq    %r10
    jnz     .Lzero_loop16

.Lzero_remainder_start:
    # Remainder: nbins % 16
    andq    $15, %r8
    jz      .Lzero_done

.Lzero_loop1:
    movq    $0, (%r9)
    addq    $8, %r9
    decq    %r8
    jnz     .Lzero_loop1

.Lzero_done:
    # Main histogram computation
    # rdi = n, rsi = data, rdx = nbins (original), rcx = hist (original)
    # We'll process data in chunks of 8 elements (since 64-bit loads)
    # Use scalar loop with software pipelining for ILP

    movq    %rdi, %r10            # r10 = n
    movq    %rsi, %r11            # r11 = data
    movq    %rdx, %r12            # r12 = nbins
    movq    %rcx, %r13            # r13 = hist

    # Check if we can use vectorized scatter/gather (AVX2 has vpgatherdd but not 64-bit)
    # AVX2 doesn't have 64-bit gather/scatter, so scalar is best for 64-bit indices
    # Unroll by 8 for ILP

    shrq    $3, %r10              # r10 = n / 8
    testq   %r10, %r10
    jz      .Lscalar_remainder

    # Prefetch first cache lines
    prefetcht0 (%r11)
    prefetcht0 64(%r11)
    prefetcht0 128(%r11)

.Lloop8:
    # Load 8 indices
    movq    (%r11), %rax
    movq    8(%r11), %rbx
    movq    16(%r11), %rcx
    movq    24(%r11), %rdx
    movq    32(%r11), %rbp
    movq    40(%r11), %r8
    movq    48(%r11), %r9
    movq    56(%r11), %r14

    # Prefetch next iteration
    prefetcht0 64(%r11)

    # Increment hist[rax]
    incq    (%r13,%rax,8)
    incq    (%r13,%rbx,8)
    incq    (%r13,%rcx,8)
    incq    (%r13,%rdx,8)
    incq    (%r13,%rbp,8)
    incq    (%r13,%r8,8)
    incq    (%r13,%r9,8)
    incq    (%r13,%r14,8)

    addq    $64, %r11
    decq    %r10
    jnz     .Lloop8

.Lscalar_remainder:
    # Process remaining n % 8 elements
    andq    $7, %rdi              # rdi = n % 8
    jz      .Ldone

.Lscalar_loop1:
    movq    (%r11), %rax
    incq    (%r13,%rax,8)
    addq    $8, %r11
    decq    %rdi
    jnz     .Lscalar_loop1

.Ldone:
    # Epilogue: Restore callee-saved registers
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size histogram, .-histogram
