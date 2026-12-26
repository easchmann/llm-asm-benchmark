.section .rodata
.align 32
.LC_m55:
    .long 0x55555555
.LC_m33:
    .long 0x33333333
.LC_m0F:
    .long 0x0F0F0F0F
.LC_m01:
    .long 0x01010101

.section .text
.globl popcount
.type popcount, @function
popcount:
    # RDI = n (count)
    # RSI = a (input array)
    # RDX = counts (output array)

    # Load 64-bit constants for scalar loop into caller-saved registers
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

    # Handle small n (1, 2, 3) with scalar code
    cmp $3, %rdi
    jbe .L_scalar

    # Broadcast constants to YMM registers (AVX2)
    vpbroadcastd .LC_m55(%rip), %ymm4   # 0x55555555
    vpbroadcastd .LC_m33(%rip), %ymm5   # 0x33333333
    vpbroadcastd .LC_m0F(%rip), %ymm6   # 0x0F0F0F0F
    vpbroadcastd .LC_m01(%rip), %ymm7   # 0x01010101

    mov %rdi, %rcx
    shr $2, %rcx            # RCX = n / 4 (number of vector iterations)
    test %rcx, %rcx
    jz .L_scalar            # Should not happen for n>=4, but safe

.L_vector_loop:
    # Load 4 x uint64_t (32 bytes) = 8 x uint32_t
    vmovdqu (%rsi), %ymm0

    # --- SWAR Popcount for 8 x 32-bit lanes ---
    # Step 1: x -= (x >> 1) & 0x55555555
    vpsrld $1, %ymm0, %ymm1
    vpand %ymm4, %ymm1, %ymm1
    vpsubd %ymm1, %ymm0, %ymm0

    # Step 2: x = (x & 0x33333333) + ((x >> 2) & 0x33333333)
    vpsrld $2, %ymm0, %ymm1
    vpand %ymm5, %ymm0, %ymm0
    vpand %ymm5, %ymm1, %ymm1
    vpaddd %ymm1, %ymm0, %ymm0

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F
    vpsrld $4, %ymm0, %ymm1
    vpaddd %ymm1, %ymm0, %ymm0
    vpand %ymm6, %ymm0, %ymm0

    # Step 4: x *= 0x01010101; x >>= 24 (popcount per 32-bit in low 8 bits)
    vpmulld %ymm7, %ymm0, %ymm0
    vpsrld $24, %ymm0, %ymm0

    # Horizontal add adjacent 32-bit pairs (in-lane)
    # Low 128:  [p0, p1, p2, p3] -> [p0+p1, p2+p3, p0+p1, p2+p3]
    # High 128: [p4, p5, p6, p7] -> [p4+p5, p6+p7, p4+p5, p6+p7]
    vphaddd %ymm0, %ymm0, %ymm0

    # Extract low 128 bits of each lane (contains sums in low 64 bits)
    vextracti128 $0, %ymm0, %xmm1   # [p0+p1, p2+p3, p0+p1, p2+p3]
    vextracti128 $1, %ymm0, %xmm2   # [p4+p5, p6+p7, p4+p5, p6+p7]

    # Zero-extend low 2 dwords of each XMM to 4 qwords in YMM
    # YMM1: [p0+p1, p2+p3, p0+p1, p2+p3]
    # YMM2: [p4+p5, p6+p7, p4+p5, p6+p7]
    vpmovzxdq %xmm1, %ymm1
    vpmovzxdq %xmm2, %ymm2

    # Merge low 128 of YMM1 and low 128 of YMM2 -> [p0+p1, p2+p3, p4+p5, p6+p7]
    # imm8 = 0x10: dest[127:0] = src1[127:0], dest[255:128] = src2[127:0]
    vperm2i128 $0x10, %ymm2, %ymm1, %ymm0

    # Store 4 x int64_t
    vmovdqu %ymm0, (%rdx)

    add $32, %rsi
    add $32, %rdx
    dec %rcx
    jnz .L_vector_loop

.L_scalar:
    # Process remaining 0..3 elements
    and $3, %rdi
    jz .L_done

.L_scalar_loop:
    mov (%rsi), %rax        # Load uint64_t

    # 64-bit SWAR Popcount in RAX -> RAX
    # Uses constants in R8 (m1), R9 (m2), R10 (m4), R11 (m8)
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rax
    and %r9, %rcx
    add %rcx, %rax

    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    # mul %r11 clobbers RDX (output pointer), save/restore it
    push %rdx
    mul %r11                # RDX:RAX = RAX * R11
    pop %rdx                # Restore output pointer

    mov %rdx, %rax          # High 64 bits of product in RDX
    shr $56, %rax           # Popcount in low 8 bits of RAX

    mov %rax, (%rdx)        # Store int64_t

    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .L_scalar_loop

.L_done:
    ret

.size popcount, .-popcount
