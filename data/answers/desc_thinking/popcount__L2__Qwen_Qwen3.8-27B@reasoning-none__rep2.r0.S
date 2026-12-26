    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V ABI:
    #   rdi = n
    #   rsi = a (const unsigned long *)
    #   rdx = counts (long *)
    #
    # We need to compute popcount of each 64-bit element.
    # We can use the popcnt instruction (BMI1) if available, but let's use a portable approach
    # or use AVX2 with a bit-counting trick.
    #
    # Actually, let's use a simple loop with the popcnt instruction if we assume it's available.
    # But the problem says we may use SSE2, AVX, AVX2. It doesn't mention BMI1.
    #
    # Let's use a software popcount approach or use a lookup-free bit counting method.
    #
    # A common method: use the formula for popcount:
    #   x = x - (x >> 1) & 0x5555...
    #   x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    #   x = (x + (x >> 4)) & 0x0F0F...
    #   x = x + (x >> 8)
    #   ... etc
    #
    # But with AVX2, we can do 8 64-bit elements at once if we use a bit-slicing approach.
    #
    # Alternative: use a table in a register? No, that's complex.
    #
    # Let me use a simple scalar approach first for correctness, then we can optimize.
    #
    # Actually, let's think about this differently. We can use the fact that:
    # popcount(x) can be computed using the "sum of bits" approach.
    #
    # For a 64-bit value, we can do:
    #   x = x - ((x >> 1) & 0x5555555555555555)
    #   x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    #   x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    #   x = x + (x >> 8)
    #   x = x + (x >> 16)
    #   x = x + (x >> 32)
    #   result = x & 0x7F
    #
    # This is 7 operations per element. For n elements, that's 7n operations.
    #
    # With AVX2, we can process 8 elements at a time (8 x 8 bytes = 64 bytes = 512 bits).
    # But the operations above are per-lane for 64-bit lanes. With AVX2 ymm registers,
    # we have 8 x 8-byte lanes. The operations like AND, ADD, SUB, SHR work per 64-bit lane
    # in AVX2 (with .dq or .qq suffixes).
    #
    # Let me implement this with AVX2, processing 8 elements at a time.

    # Save n
    mov     r12, rdi          # r12 = n
    mov     r13, rsi          # r13 = a
    mov     r14, rdx          # r14 = counts

    # Check if n == 0
    test    r12, r12
    je      .done

    # We'll use a loop that processes 8 elements at a time when possible.
    # First, handle the main loop for 8-element chunks.

    # Number of 8-element chunks
    mov     r8, r12
    shr     r8, 3             # r8 = n / 8
    # r12 = n % 8
    and     r12, 7

.L_main_loop:
    test    r8, r8
    je      .L_tail

    # Load 8 unsigned long (64-bit) values from a
    # a is at r13, 8 * 8 = 64 bytes
    vmovdqu ymm0, [r13]       # bytes 0-31: 4 x 64-bit
    vmovdqu ymm1, [r13+32]    # bytes 32-63: 4 x 64-bit
    add     r13, 64

    # Process ymm0
    # x = x - ((x >> 1) & 0x5555555555555555)
    vpand   ymm2, ymm0, [rip + .mask5555]  # (x >> 1) & 0x5555...  -- wait, need to shift first
    # Let me redo this more carefully.

    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    vpsrlvq ymm2, ymm0, [rip + .shift1_qq]  # x >> 1
    vpand   ymm2, ymm2, [rip + .mask5555]   # & 0x5555...
    vpsubq  ymm0, ymm0, ymm2                # x - ...

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    vpsrlvq ymm2, ymm0, [rip + .shift2_qq]  # x >> 2
    vpand   ymm2, ymm2, [rip + .mask3333]   # & 0x3333...
    vpand   ymm3, ymm0, [rip + .mask3333]   # x & 0x3333...
    vpaddd  ymm0, ymm3, ymm2                # (x & 0x3333) + ((x>>2) & 0x3333)
    # Note: vpaddd works on 32-bit lanes, but we need 64-bit. Actually for the addition,
    # since the values in each 16-bit half are small (at most 8), using vpaddd on 32-bit
    # lanes is fine because the 64-bit lane is split into two 32-bit halves and there's
    # no carry between them. Actually wait - we need to be careful. Let me use vpaddd which
    # operates on 32-bit lanes. Since after step 2, each 16-bit group has at most 4 bits set
    # (value 0-4), the 32-bit sums will be small. Actually let me just use vpaddd for simplicity
    # - the max value in any 32-bit lane after this step is at most 8 (4+4), so no overflow issues.

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    vpsrlvq ymm2, ymm0, [rip + .shift4_qq]  # x >> 4
    vpaddd  ymm2, ymm0, ymm2                # x + (x >> 4)
    vpand   ymm0, ymm2, [rip + .mask0F0F]   # & 0x0F0F...

    # Step 4: x = x + (x >> 8)
    vpsrlvq ymm2, ymm0, [rip + .shift8_qq]  # x >> 8
    vpaddd  ymm0, ymm0, ymm2                # x + (x >> 8)

    # Step 5: x = x + (x >> 16)
    vpsrlvq ymm2, ymm0, [rip + .shift16_qq] # x >> 16
    vpaddd  ymm0, ymm0, ymm2                # x + (x >> 16)

    # Step 6: x = x + (x >> 32)
    vpsrlvq ymm2, ymm0, [rip + .shift32_qq] # x >> 32
    vpaddd  ymm0, ymm0, ymm2                # x + (x >> 32)

    # Step 7: result = x & 0x7F
    vpand   ymm0, ymm0, [rip + .mask7F]     # & 0x7F in each 64-bit lane

    # Store ymm0 (4 results)
    vmovdqu [r14], ymm0
    add     r14, 32

    # Now process ymm1 (the other 4 elements)
    vpsrlvq ymm2, ymm1, [rip + .shift1_qq]
    vpand   ymm2, ymm2, [rip + .mask5555]
    vpsubq  ymm1, ymm1, ymm2

    vpsrlvq ymm2, ymm1, [rip + .shift2_qq]
    vpand   ymm2, ymm2, [rip + .mask3333]
    vpand   ymm3, ymm1, [rip + .mask3333]
    vpaddd  ymm1, ymm3, ymm2

    vpsrlvq ymm2, ymm1, [rip + .shift4_qq]
    vpaddd  ymm2, ymm1, ymm2
    vpand   ymm1, ymm2, [rip + .mask0F0F]

    vpsrlvq ymm2, ymm1, [rip + .shift8_qq]
    vpaddd  ymm1, ymm1, ymm2

    vpsrlvq ymm2, ymm1, [rip + .shift16_qq]
    vpaddd  ymm1, ymm1, ymm2

    vpsrlvq ymm2, ymm1, [rip + .shift32_qq]
    vpaddd  ymm1, ymm1, ymm2

    vpand   ymm1, ymm1, [rip + .mask7F]

    # Store ymm1 (4 results)
    vmovdqu [r14], ymm1
    add     r14, 32

    dec     r8
    jmp     .L_main_loop

.L_tail:
    # Handle remaining r12 elements (0 to 7)
    test    r12, r12
    je      .done

    # Process remaining elements one at a time
    # Use a simple scalar popcount
    xor     r15d, r15d        # counter for remaining
.L_tail_loop:
    test    r12, r12
    je      .done

    mov     r15, [r13]
    add     r13, 8

    # Popcount of r15
    # Step 1
    mov     r9, r15
    shr     r9, 1
    and     r9, 0x5555555555555555
    sub     r15, r9

    # Step 2
    mov     r10, r15
    shr     r10, 2
    and     r10, 0x3333333333333333
    and     r11, r15, 0x3333333333333333
    add     r15, r11
    add     r15, r10

    # Step 3
    mov     r9, r15
    shr     r9, 4
    add     r15, r9
    and     r15, 0x0F0F0F0F0F0F0F0F

    # Step 4
    mov     r9, r15
    shr     r9, 8
    add     r15, r9

    # Step 5
    mov     r9, r15
    shr     r9, 16
    add     r15, r9

    # Step 6
    mov     r9, r15
    shr     r9, 32
    add     r15, r9

    # Step 7
    and     r15, 0x7F

    mov     [r14], r15
    add     r14, 8

    dec     r12
    jmp     .L_tail_loop

.done:
    ret

    .align 32
.mask5555:
    .quad 0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555

.mask3333:
    .quad 0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333

.mask0F0F:
    .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F

.mask7F:
    .quad 0x7F, 0x7F, 0x7F, 0x7F

.shift1_qq:
    .dword 1, 1, 1, 1, 1, 1, 1, 1

.shift2_qq:
    .dword 2, 2, 2, 2, 2, 2, 2, 2

.shift4_qq:
    .dword 4, 4, 4, 4, 4, 4, 4, 4

.shift8_qq:
    .dword 8, 8, 8, 8, 8, 8, 8, 8

.shift16_qq:
    .dword 16, 16, 16, 16, 16, 16, 16, 16

.shift32_qq:
    .dword 32, 32, 32, 32, 32, 32, 32, 32

    .section .note.GNU-stack,"",@progbits
