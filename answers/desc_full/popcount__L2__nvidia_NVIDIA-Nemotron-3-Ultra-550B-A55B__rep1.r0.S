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
    # Lane 0 (low 128):  [p0, p1, p0, p1]
    # Lane 1 (high 128): [p2, p3, p2, p3]
    vphaddd %ymm0, %ymm0, %ymm0

    # Extract low 128 bits of each lane (contains p0,p1 and p2,p3 in low 64 bits)
    vextracti128 $0, %ymm0, %xmm1
    vextracti128 $1, %ymm0, %xmm2

    # Zero-extend low 2 dwords of each XMM to 4 qwords in YMM
    # YMM1: [p0, p1, p0, p1]
    # YMM2: [p2, p3, p2, p3]
    vpmovzxdq %xmm1, %ymm1
    vpmovzxdq %xmm2, %ymm2

    # Merge low 128 of YMM1 and YMM2 -> [p0, p1, p2, p3]
    vperm2i128 $0, %ymm2, %ymm1, %ymm0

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
    mov %rax, %r8
    shr $1, %r8
    and $0x5555555555555555, %r8
    sub %r8, %rax

    mov %rax, %r8
    shr $2, %r8
    and $0x3333333333333333, %rax
    and $0x3333333333333333, %r8
    add %r8, %rax

    mov %rax, %r8
    shr $4, %r8
    add %r8, %rax
    and $0x0F0F0F0F0F0F0F0F, %rax

    mov $0x0101010101010101, %r8
    mul %r8                 # RDX:RAX = RAX * R8
    mov %rdx, %rax
    shr $56, %rax           # Popcount in low 8 bits of RAX

    mov %rax, (%rdx)        # Store int64_t

    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .L_scalar_loop

.L_done:
    ret

.size popcount, .-popcount
