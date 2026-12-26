.section .rodata
.align 16
.Llut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lshuf_pack:
    .byte 0, 1, 0x80, 0x80, 8, 9, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80

.section .text
.globl popcount
.type popcount, @function
popcount:
    # RDI = n (long)
    # RSI = a (const unsigned long *)
    # RDX = counts (long *)

    testq   %rdi, %rdi
    jle     .Lreturn

    # Compute number of elements to process in vector loop (multiple of 4)
    movq    %rdi, %rax
    andq    $-4, %rax                 # RAX = n_vec
    testq   %rax, %rax
    jz      .Lscalar_entry            # n < 4, skip vector loop

    # Setup constants
    vpbroadcastb $0x0F, %ymm0         # YMM0 = mask 0x0F (for nibble masking)
    vpxor   %ymm1, %ymm1, %ymm1       # YMM1 = zero
    vmovdqa .Llut(%rip), %xmm2        # Load 16-byte LUT
    vinserti128 $1, %xmm2, %ymm2, %ymm2  # Duplicate LUT to high lane of YMM2
    vmovdqa .Lshuf_pack(%rip), %xmm3  # Load shuffle pack mask (XMM3)

    xorq    %rcx, %rcx                # RCX = element index

.Lvector_loop:
    # Load 4 x 64-bit integers (32 bytes)
    vmovdqu (%rsi, %rcx, 8), %ymm4

    # Split bytes into low/high nibbles
    vpand   %ymm0, %ymm4, %ymm5       # YMM5 = low nibbles
    vpsrlw  $4, %ymm4, %ymm6          # YMM6 = high nibbles (shifted to low bits of word)
    vpand   %ymm0, %ymm6, %ymm6       # YMM6 = masked high nibbles

    # Lookup popcount for each nibble (0-15)
    vpshufb %ymm2, %ymm5, %ymm5       # YMM5 = popcnt(low nibbles)
    vpshufb %ymm2, %ymm6, %ymm6       # YMM6 = popcnt(high nibbles)

    # Sum nibble counts -> byte popcounts (0-8)
    vpaddb  %ymm6, %ymm5, %ymm5

    # Horizontal sum of 8 bytes per qword -> 16-bit count in low word of each qword
    vpsadbw %ymm1, %ymm5, %ymm5       # YMM5 has 4x 16-bit counts at offsets 0, 64, 128, 192

    # Extract high 128 bits (elements 2, 3) to YMM6 (zeroes high 128 of YMM6)
    vextracti128 $1, %ymm5, %ymm6

    # Pack 16-bit counts into 32-bit dwords (zero extended) for vpmovzxdq
    # Low lane (XMM5) -> counts 0, 1 in dwords 0, 1
    vpshufb %xmm3, %xmm5, %xmm5
    # High lane (XMM6) -> counts 2, 3 in dwords 0, 1
    vpshufb %xmm3, %xmm6, %xmm6

    # Expand 4 dwords to 4 qwords
    vpmovzxdq %xmm5, %ymm5            # YMM5 = [c0, c1, 0, 0]
    vpmovzxdq %xmm6, %ymm6            # YMM6 = [c2, c3, 0, 0]

    # Merge high lane into YMM5
    vinserti128 $1, %xmm6, %ymm5, %ymm5  # YMM5 = [c0, c1, c2, c3]

    # Store 4 x 64-bit counts
    vmovdqu %ymm5, (%rdx, %rcx, 8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jne     .Lvector_loop

.Lscalar_entry:
    # Process remainder elements (0-3) using scalar popcnt
    subq    %rcx, %rdi                # RDI = remaining count
    jz      .Lreturn

.Lscalar_loop:
    movq    (%rsi, %rcx, 8), %r8
    popcnt  %r8, %r8
    movq    %r8, (%rdx, %rcx, 8)
    incq    %rcx
    decq    %rdi
    jnz     .Lscalar_loop

.Lreturn:
    ret

.size popcount, .-popcount
