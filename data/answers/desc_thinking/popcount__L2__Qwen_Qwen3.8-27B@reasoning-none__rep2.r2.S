    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V ABI:
    #   rdi = n
    #   rsi = a (const unsigned long *)
    #   rdx = counts (long *)
    #
    # Compute popcount for each 64-bit element in a, store in counts.

    movq    r12, rdi          # r12 = n
    movq    r13, rsi          # r13 = a
    movq    r14, rdx          # r14 = counts

    # Check if n == 0
    testq   r12, r12
    je      .done

    # We'll process 4 elements at a time using YMM registers (AVX2).
    # First, handle the main loop for 4-element chunks.

    # Number of 4-element chunks
    movq    r8, r12
    shrq    r8, 2             # r8 = n / 4
    andq    r12, $3           # r12 = n % 4

.L_main_loop:
    testq   r8, r8
    je      .L_tail

    # Load 4 unsigned long (64-bit) values from a (32 bytes)
    vmovdqu ymm0, [r13]
    addq    r13, $32

    # Process ymm0 with software popcount using 64-bit lane operations
    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    vpsrlq  ymm1, ymm0, $1
    vpandq  ymm1, ymm1, [rip + .mask5555]
    vpsubq  ymm0, ymm0, ymm1

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    vpsrlq  ymm1, ymm0, $2
    vpandq  ymm1, ymm1, [rip + .mask3333]
    vpandq  ymm2, ymm0, [rip + .mask3333]
    vpaddd  ymm0, ymm2, ymm1

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    vpsrlq  ymm1, ymm0, $4
    vpaddd  ymm0, ymm0, ymm1
    vpandq  ymm0, ymm0, [rip + .mask0F0F]

    # Step 4: x = x + (x >> 8)
    vpsrlq  ymm1, ymm0, $8
    vpaddd  ymm0, ymm0, ymm1

    # Step 5: x = x + (x >> 16)
    vpsrlq  ymm1, ymm0, $16
    vpaddd  ymm0, ymm0, ymm1

    # Step 6: x = x + (x >> 32)
    vpsrlq  ymm1, ymm0, $32
    vpaddd  ymm0, ymm0, ymm1

    # Step 7: result = x & 0x7F
    vpandq  ymm0, ymm0, [rip + .mask7F]

    # Store 4 results
    vmovdqu [r14], ymm0
    addq    r14, $32

    decq    r8
    jmp     .L_main_loop

.L_tail:
    # Handle remaining r12 elements (0 to 3)
    testq   r12, r12
    je      .done

.L_tail_loop:
    testq   r12, r12
    je      .done

    movq    r15, [r13]
    addq    r13, $8

    # Popcount of r15 using software method
    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    movq    r9, r15
    shrq    r9, $1
    andq    r9, $0x5555555555555555
    subq    r15, r9

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movq    r10, r15
    shrq    r10, $2
    andq    r10, $0x3333333333333333
    andq    r11, r15, $0x3333333333333333
    addq    r15, r11
    addq    r15, r10

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq    r9, r15
    shrq    r9, $4
    addq    r15, r9
    andq    r15, $0x0F0F0F0F0F0F0F0F

    # Step 4: x = x + (x >> 8)
    movq    r9, r15
    shrq    r9, $8
    addq    r15, r9

    # Step 5: x = x + (x >> 16)
    movq    r9, r15
    shrq    r9, $16
    addq    r15, r9

    # Step 6: x = x + (x >> 32)
    movq    r9, r15
    shrq    r9, $32
    addq    r15, r9

    # Step 7: result = x & 0x7F
    andq    r15, $0x7F

    movq    [r14], r15
    addq    r14, $8

    decq    r12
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

    .section .note.GNU-stack,"",@progbits
