    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Arguments:
    #   rdi = n
    #   rsi = a
    #   rdx = counts

    # Handle scalar for the first elements if needed (we'll use AVX2 for all)
    # Since n >= 1, we can start with vector loop directly

    # Check if n >= 4 (to use AVX2)
    cmp $4, %rdi
    jl  .Lscalar_loop

    # Vector loop - process 4 elements per iteration
    xor %ecx, %ecx          # i = 0
.Lvector_loop:
    # Load 4 unsigned long values (32 bytes)
    vmovdqu (%rsi,%rcx,8), %ymm0   # load a[i..i+3]

    # We need to popcount each 64-bit element.
    # Use the technique: x - ((x >> 1) & 0x5555...) etc.
    # But since we're vectorized, use a byte-based approach:
    # 1. Unpack bytes and use AVX2's popcount instruction? 
    # Actually, we can use the SSSE3/AVX2 method of unpacking and summing.

    # Method: Use vpsadbw (sums of absolute differences) after masking.
    # Better: use the vpopcntq instruction? No, that's AVX-512.
    # So we do manual popcount per byte using the standard bit-trick.

    # Step 1: movemask? No, we'll use the classical bit-parallel method.

    # First, copy the vector
    vmovdqa %ymm0, %ymm1

    # Shift right by 1
    vpsrlq $1, %ymm0, %ymm0

    # Mask: 0x5555555555555555
    vmovdqa .Lmask_low, %ymm2
    vpand %ymm2, %ymm0, %ymm0
    vpsubq %ymm0, %ymm1, %ymm0   # x - ((x>>1) & mask)

    # Now have count in groups of 2 bits

    # Step 2: mask for 0x3333333333333333
    vmovdqa .Lmask_mid, %ymm1
    vpand %ymm1, %ymm0, %ymm2    # (x & mask)
    vpsrlq $2, %ymm0, %ymm0
    vpand %ymm1, %ymm0, %ymm0
    vpaddq %ymm2, %ymm0, %ymm0   # groups of 4 bits

    # Step 3: mask for 0x0F0F0F0F0F0F0F0F
    vmovdqa .Lmask_high, %ymm1
    vpand %ymm1, %ymm0, %ymm2
    vpsrlq $4, %ymm0, %ymm0
    vpand %ymm1, %ymm0, %ymm0
    vpaddq %ymm2, %ymm0, %ymm0   # groups of 8 bits

    # Now each byte contains the popcount of that byte.
    # We need to sum all bytes within each 64-bit lane.

    # Use vpsadbw trick: subtract zero and sum adjacent bytes
    # vpsadbw against zero gives sums of |byte - 0| = byte values in 64-bit lanes.
    vpxor %ymm1, %ymm1, %ymm1
    vpsadbw %ymm1, %ymm0, %ymm0   # now each 64-bit lane contains the total popcount

    # Store results
    vmovdqu %ymm0, (%rdx,%rcx,8)

    # Increment i by 4
    add $4, %rcx
    sub $4, %rdi
    cmp $4, %rdi
    jge .Lvector_loop

    # Handle remaining elements (0-3)
    test %rdi, %rdi
    jz  .Ldone

.Lscalar_loop:
    # Process one element at a time
    mov (%rsi,%rcx,8), %rax
    # Compute popcount using bit tricks
    mov %rax, %r8
    shr $1, %r8
    movabs $0x5555555555555555, %r9
    and %r9, %r8
    sub %r8, %rax

    mov %rax, %r8
    movabs $0x3333333333333333, %r9
    mov %rax, %r10
    and %r9, %r10
    shr $2, %r8
    and %r9, %r8
    add %r10, %r8
    mov %r8, %rax

    mov %rax, %r8
    movabs $0x0F0F0F0F0F0F0F0F, %r9
    mov %rax, %r10
    and %r9, %r10
    shr $4, %r8
    and %r9, %r8
    add %r10, %r8
    mov %r8, %rax

    # Now multiply by 0x0101010101010101 and shift right 56
    movabs $0x0101010101010101, %r9
    imul %r9, %rax
    shr $56, %rax

    mov %rax, (%rdx,%rcx,8)
    inc %rcx
    dec %rdi
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 32
.Lmask_low:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.Lmask_mid:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.Lmask_high:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
