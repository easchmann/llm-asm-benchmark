    .text
    .globl  popcount
    .type   popcount, @function
popcount:
    # Arguments:
    #   rdi = n (number of unsigned longs)
    #   rsi = a
    #   rdx = counts

    testq   %rdi, %rdi
    jle     .done

    # Constants in ymm registers
    vmovdqu .LC1(%rip), %ymm8       # 0x5555555555555555 per qword
    vmovdqu .LC2(%rip), %ymm9       # 0x3333333333333333 per qword
    vmovdqu .LC3(%rip), %ymm10      # 0x0F0F0F0F0F0F0F0F per qword

    cmpq    $4, %rdi
    jl      .scalar_loop

    # Zero register for sign extension / byte weights
    vpxor   %ymm15, %ymm15, %ymm15
    # Byte weights for horizontal sum: [8,7,6,5,4,3,2,1] repeated
    vmovdqu .LC4(%rip), %ymm14      # 0x0807060504030201 pattern per qword lane? 
    # Actually we'll use the multiply-by-0x01... trick correctly instead.

    # Simpler approach: svml-free SWAR per 64-bit, then horizontal-sum bytes via
    # vpmaddubsw / vpmaddwd, then pshufb-style 64-bit fixup.
    #
    # Actually the cleanest correct method:
    #   1. Count bits per byte (SWAR stages) => each byte holds 0..8
    #   2. Use vpmaddubsw (byte multiply-add) to sum adjacent bytes into words
    #   3. Use vpmaddwd to sum adjacent words into dwords
    #   4. Then need to sum the two dwords in each 64-bit lane
    #
    # Steps 2-4 give us sum of bytes per 64-bit lane. After vpmaddwd we have
    # 2 dwords per 64-bit lane. Sum them with a horizontal add per lane.

    # Actually the classic trick (SSE2 popcnt of 8 bytes->2 qwords):
    # After step 3 (per-byte counts in x), do:
    #   x *= 0x0101010101010101  (unsigned multiply)
    #   count = x >> 56
    # This works per 64-bit lane, NOT per 128-bit lane!
    # We need vpmullq (AVX-512) OR emulate per-lane 64-bit multiply.
    #
    # Alternative that works in AVX2: use vpmaddubsw + vpmaddwd + transpose.
    # Let's just do the multiply via shuffle-add pattern.

    # Per-byte counts are in ymm0 after stage 3.
    # Sum bytes per 64-bit lane:
    # Let ymm1 = permuted version of ymm0 with each 64-bit lane shifted left by 32 bits.
    # sum64 = ymm0 + ymm1   (bytes summed in 32-bit halves)
    # then + (sum64 << 16),  + (sum64 << 8)  ... nasty.
    #
    # Cleanest: use vpsadbw trick.
    # vpsadbw sums bytes within each 64-bit block producing one qword per block.
    # But vpsadbw needs 64-bit blocks on 128-bit XMIs.

    # Actually vpsadbw ymm, ymm, ymm exists in AVX2 and sums bytes per 64-bit block.
    vpxor   %ymm6, %ymm6, %ymm6     # zero for psadbw against 0

.vec_loop:
    vmovdqu (%rsi), %ymm0
    addq    $32, %rsi

    # Stage 1
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm8, %ymm1, %ymm1
    vpand   %ymm8, %ymm0, %ymm2
    vpaddb  %ymm1, %ymm2, %ymm0     # ymm0 = (v & 0x55..) + ((v>>1) & 0x55..)

    # Stage 2
    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm9, %ymm1, %ymm1
    vpand   %ymm9, %ymm0, %ymm2
    vpaddb  %ymm1, %ymm2, %ymm0

    # Stage 3
    vpsrlq  $4, %ymm0, %ymm1
    vpand   %ymm10, %ymm1, %ymm1
    vpand   %ymm10, %ymm0, %ymm2
    vpaddb  %ymm1, %ymm2, %ymm0     # byte-wise popcnt in each byte

    # Sum bytes within each 64-bit lane
    vpsadbw %ymm6, %ymm0, %ymm0     # ymm0[i] = sum of bytes in each 8-byte block

    vmovdqu %ymm0, (%rdx)
    addq    $32, %rdx

    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .vec_loop

    testq   %rdi, %rdi
    jle     .done

.scalar_loop:
    movq    (%rsi), %rax
    addq    $8, %rsi

    movq    %rax, %rcx
    shrq    $1, %rcx
    movabsq $0x5555555555555555, %r8
    andq    %r8, %rcx
    andq    %r8, %rax
    addq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $2, %rcx
    movabsq $0x3333333333333333, %r8
    andq    %r8, %rcx
    andq    %r8, %rax
    addq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $4, %rcx
    movabsq $0x0F0F0F0F0F0F0F0F, %r8
    andq    %r8, %rcx
    andq    %r8, %rax
    addq    %rcx, %rax

    movabsq $0x0101010101010101, %r8
    imulq   %r8
    shrq    $56, %rax

    movq    %rax, (%rdx)
    addq    $8, %rdx

    decq    %rdi
    jnz     .scalar_loop

.done:
    vzeroupper
    ret

    .size   popcount, .-popcount

    .section .rodata
    .align 32
.LC1:
    .quad   0x5555555555555555
    .quad   0x5555555555555555
    .quad   0x5555555555555555
    .quad   0x5555555555555555
.LC2:
    .quad   0x3333333333333333
    .quad   0x3333333333333333
    .quad   0x3333333333333333
    .quad   0x3333333333333333
.LC3:
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
.LC4:
    .quad   0x0807060504030201
    .quad   0x0807060504030201
    .quad   0x0807060504030201
    .quad   0x0807060504030201
