.section .rodata
.balign 32
.Llut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lshuf_pack:
    .byte 0, 1, 0x80, 0x80, 8, 9, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80, 0x80
.Lmask:
    .byte 0x0F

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
    andq    $-4, %rax                 # RAX = n_vec (multiple of 4)
    testq   %rax, %rax
    jz      .Lremainder_entry         # n < 4, skip 4-element vector loop

    # Setup constants
    vpbroadcastb .Lmask(%rip), %ymm0  # YMM0 = mask 0x0F (for nibble masking)
    vpxor   %ymm1, %ymm1, %ymm1       # YMM1 = zero
    vmovdqa .Llut(%rip), %ymm2        # Load 32-byte LUT (duplicated for both lanes)
    vmovdqa .Lshuf_pack(%rip), %xmm3  # Load shuffle pack mask (XMM3)

    xorq    %rcx, %rcx                # RCX = element index

.Lvector_loop_4:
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
    vpsadbw %ymm1, %ymm5, %ymm5       # YMM5 has 4x 16-bit counts at bytes 0,8,16,24

    # Extract high 128 bits (elements 2, 3) to XMM6
    vextracti128 $1, %ymm5, %xmm6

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
    jne     .Lvector_loop_4

.Lremainder_entry:
    # Process remainder elements (0-3) using 2-element XMM vector loop
    subq    %rcx, %rdi                # RDI = remaining count (0-3)
    jz      .Lreturn

    # Setup XMM constants (low 128 bits of YMM registers already hold correct values)
    # YMM0 low 128 = 0x0F mask, YMM1 low 128 = 0, YMM2 low 128 = LUT
    # XMM3 = shuffle pack mask

.Lvector_loop_2:
    cmpq    $2, %rdi
    jb      .Lscalar_one              # If 1 remaining, handle scalar

    # Load 2 x 64-bit integers (16 bytes)
    vmovdqu (%rsi, %rcx, 8), %xmm4

    # Split bytes into low/high nibbles (XMM version)
    vpand   %xmm0, %xmm4, %xmm5       # XMM5 = low nibbles
    vpsrlw  $4, %xmm4, %xmm6          # XMM6 = high nibbles
    vpand   %xmm0, %xmm6, %xmm6       # XMM6 = masked high nibbles

    # Lookup popcount for each nibble (0-15)
    vpshufb %xmm2, %xmm5, %xmm5       # XMM5 = popcnt(low nibbles)
    vpshufb %xmm2, %xmm6, %xmm6       # XMM6 = popcnt(high nibbles)

    # Sum nibble counts -> byte popcounts (0-8)
    vpaddb  %xmm6, %xmm5, %xmm5

    # Horizontal sum of 8 bytes per qword -> 16-bit count in low word of each qword
    vpsadbw %xmm1, %xmm5, %xmm5       # XMM5 has 2x 16-bit counts at bytes 0,8

    # Pack 16-bit counts into 32-bit dwords
    vpshufb %xmm3, %xmm5, %xmm5       # XMM5 = [c0, 0, c1, 0] as dwords

    # Expand 2 dwords to 2 qwords (low 128 of YMM5)
    vpmovzxdq %xmm5, %ymm5            # YMM5 low 128 = [c0, c1]

    # Store 2 x 64-bit counts
    vmovdqu %xmm5, (%rdx, %rcx, 8)

    addq    $2, %rcx
    subq    $2, %rdi
    jmp     .Lvector_loop_2

.Lscalar_one:
    # Process final single element using XMM (load 8 bytes, zero upper)
    vmovq   (%rsi, %rcx, 8), %xmm4

    # Split bytes into low/high nibbles
    vpand   %xmm0, %xmm4, %xmm5
    vpsrlw  $4, %xmm4, %xmm6
    vpand   %xmm0, %xmm6, %xmm6

    # Lookup
    vpshufb %xmm2, %xmm5, %xmm5
    vpshufb %xmm2, %xmm6, %xmm6

    # Sum
    vpaddb  %xmm6, %xmm5, %xmm5

    # Horizontal sum
    vpsadbw %xmm1, %xmm5, %xmm5       # Count in low word of XMM5

    # Pack (only need first dword)
    vpshufb %xmm3, %xmm5, %xmm5       # XMM5 dword0 = count

    # Expand to qword
    vpmovzxdq %xmm5, %ymm5            # YMM5 qword0 = count

    # Store single 64-bit count
    vmovq   %xmm5, (%rdx, %rcx, 8)

.Lreturn:
    ret

.size popcount, .-popcount
