.section .text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n (number of elements)
    # rsi = pointer to array a (const unsigned long *)
    # rdx = pointer to array counts (long *)

    testq   %rdi, %rdi
    je      .Lend

    # Process 8 elements per iteration using AVX2
    movq    %rdi, %rcx
    shrq    $3, %rcx          # rcx = n / 8
    je      .Lprocess_remainder

.Lloop8:
    # Load 8 x 64-bit elements (512 bits = 4 x 256-bit registers)
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)
    vmovdqu %ymm2, 64(%rsi)
    vmovdqu %ymm3, 96(%rsi)

    # popcount bytes
    vpopcntb %ymm0, %ymm0
    vpopcntb %ymm1, %ymm1
    vpopcntb %ymm2, %ymm2
    vpopcntb %ymm3, %ymm3

    # Horizontal sum of bytes in 64-bit lanes
    # vpsadbw against zero sums bytes into 64-bit qwords
    vpxor   %ymm4, %ymm4, %ymm4
    vpsadbw %ymm4, %ymm0, %ymm0
    vpsadbw %ymm4, %ymm1, %ymm1
    vpsadbw %ymm4, %ymm2, %ymm2
    vpsadbw %ymm4, %ymm3, %ymm3

    # Store 8 x 64-bit results
    vmovdqu %ymm0, (%rdx)
    vmovdqu %ymm1, 32(%rdx)
    vmovdqu %ymm2, 64(%rdx)
    vmovdqu %ymm3, 96(%rdx)

    addq    $64, %rsi         # advance a by 8 * 8 = 64 bytes
    addq    $64, %rdx         # advance counts by 64 bytes
    decq    %rcx
    jne     .Lloop8

.Lprocess_remainder:
    andq    $7, %rdi          # rdi = n % 8
    je      .Lend

    # Process remaining 1-7 elements using scalar popcnt
    movq    %rdi, %rcx
.Lloop1:
    movq    (%rsi), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lloop1

.Lend:
    vzeroupper
    ret

.size popcount, .-popcount
