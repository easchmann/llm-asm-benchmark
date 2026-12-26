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

    mov     r12, rdi          # r12 = n
    mov     r13, rsi          # r13 = a
    mov     r14, rdx          # r14 = counts

    # Check if n == 0
    test    r12, r12
    je      .done

    # We'll process 4 elements at a time using YMM registers (AVX2).
    # First, handle the main loop for 4-element chunks.

    # Number of 4-element chunks
    mov     r8, r12
    shr     r8, $2            # r8 = n / 4
    and     r12, $3           # r12 = n % 4

.L_main_loop:
    test    r8, r8
    je      .L_tail

    # Load 4 unsigned long (64-bit) values from a (32 bytes)
    vmovdqu ymm0, [r13]
    add     r13, $32

    # Process ymm0 with software popcount using 64-bit lane operations
    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    vpsrlq  ymm1, ymm0, $1
    vmovdqu ymm2, [rip + .mask5555]
    vpandq  ymm1, ymm1, ymm2
    vpsubq  ymm0, ymm0, ymm1

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    vpsrlq  ymm1, ymm0, $2
    vmovdqu ymm2, [rip + .mask3333]
    vpandq  ymm1, ymm1, ymm2
    vpandq  ymm2, ymm0, ymm2
    vpaddd  ymm0, ymm2, ymm1

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    vpsrlq  ymm1, ymm0, $4
    vpaddd  ymm0, ymm0, ymm1
    vmovdqu ymm2, [rip + .mask0F0F]
    vpandq  ymm0, ymm0, ymm2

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
    vmovdqu ymm1, [rip + .mask7F]
    vpandq  ymm0, ymm0, ymm1

    # Store 4 results
    vmovdqu [r14], ymm0
    add     r14, $32

    dec     r8
    jmp     .L_main_loop

.L_tail:
    # Handle remaining r12 elements (0 to 3)
    test    r12, r12
    je      .done

.L_tail_loop:
    test    r12, r12
    je      .done

    mov     r15, [r13]
    add     r13, $8

    # Popcount of r15 using software method
    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    mov     r9, r15
    shr     r9, $1
    and     r9, $0x5555555555555555
    sub     r15, r9

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    mov     r10, r15
    shr     r10, $2
    and     r10, $0x3333333333333333
    and     r11, r15, $0x3333333333333333
    add     r15, r11
    add     r15, r10

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    mov     r9, r15
    shr     r9, $4
    add     r15, r9
    and     r15, $0x0F0F0F0F0F0F0F0F

    # Step 4: x = x + (x >> 8)
    mov     r9, r15
    shr     r9, $8
    add     r15, r9

    # Step 5: x = x + (x >> 16)
    mov     r9, r15
    shr     r9, $16
    add     r15, r9

    # Step 6: x = x + (x >> 32)
    mov     r9, r15
    shr     r9, $32
    add     r15, r9

    # Step 7: result = x & 0x7F
    and     r15, $0x7F

    mov     [r14], r15
    add     r14, $8

    dec     r12
    jmp     .L_tail_loop

.done:
    vzeroupper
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
