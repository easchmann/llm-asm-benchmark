.section .text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n (number of elements)
    # rsi = pointer to array a (const unsigned long *)
    # rdx = pointer to array counts (long *)

    testq   %rdi, %rdi
    je      .Lend

    # Process 4 elements per iteration using AVX2 (256-bit = 4 x 64-bit)
    movq    %rdi, %rcx
    shrq    $2, %rcx          # rcx = n / 4
    je      .Lprocess_remainder

.Lloop4:
    # Load 4 x 64-bit elements (256 bits)
    vmovdqu %ymm0, (%rsi)

    # popcount bytes (AVX2 instruction)
    vpopcntb %ymm0, %ymm0

    # Horizontal sum of bytes in 64-bit lanes
    # vpsadbw against zero sums bytes into 64-bit qwords
    vpxor   %ymm1, %ymm1, %ymm1
    vpsadbw %ymm1, %ymm0, %ymm0

    # Store 4 x 64-bit results
    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi         # advance a by 4 * 8 = 32 bytes
    addq    $32, %rdx         # advance counts by 32 bytes
    decq    %rcx
    jne     .Lloop4

.Lprocess_remainder:
    andq    $3, %rdi          # rdi = n % 4
    je      .Lend

    # Process remaining 1-3 elements using scalar popcnt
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
