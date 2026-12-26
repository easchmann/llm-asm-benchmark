    .text
    .globl popcount
    .type popcount, @function
    .section .rodata
    .align 32
.L5555:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.L3333:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.L0F0F:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .text

popcount:
    # rdi = n, rsi = a, rdx = counts
    # Compute number of 4-element (32-byte) blocks we can process with AVX
    movq    %rdi, %rcx
    shrq    $2, %rcx             # rcx = n / 4 (number of 32-byte chunks)

    # Load masks into ymm registers
    vmovdqu .L5555(%rip), %ymm4
    vmovdqu .L3333(%rip), %ymm5
    vmovdqu .L0F0F(%rip), %ymm6

    # If no full 4-element chunks, jump to tail
    testq   %rcx, %rcx
    jz      .Ltail

    .Lvec_loop:
        vmovdqu (%rsi), %ymm0

        # Step 1: count2 = x - ((x >> 1) & 0x5555555555555555)
        vpsrlq  $1, %ymm0, %ymm1
        vpand   %ymm4, %ymm1, %ymm1
        vpsubq  %ymm1, %ymm0, %ymm0

        # Step 2: count4 = (count2 & 0x3333...) + ((count2 >> 2) & 0x3333...)
        vpsrlq  $2, %ymm0, %ymm1
        vpand   %ymm5, %ymm1, %ymm1
        vpand   %ymm5, %ymm0, %ymm0
        vpaddq  %ymm1, %ymm0, %ymm0

        # Step 3: count8 = (count4 + (count4 >> 4)) & 0x0F0F...
        vpsrlq  $4, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpand   %ymm6, %ymm0, %ymm0

        # Step 4: Horizontal sum of the four 4-bit values in each 64-bit lane
        # After step 3, each 64-bit lane has 16 nibbles, each holding a 4-bit popcount.
        # We sum them by successive shifts and adds within each 64-bit lane.
        #
        # y0 = y0 + (y0 >> 4)   -> each byte has sum of 2 nibbles (max 30)
        # y0 = y0 + (y0 >> 8)   -> each 16-bit word has sum of 4 nibbles (max 60)
        # y0 = y0 + (y0 >> 16)  -> each 32-bit word has sum of 8 nibbles (max 120)
        # y0 = y0 + (y0 >> 32)  -> each 64-bit lane has total popcount (max 240)
        #
        # No overflow issues since max values fit well within their field sizes.

        vpsrlq  $4, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0

        vpsrlq  $8, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0

        vpsrlq  $16, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0

        vpsrlq  $32, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0

        # Now ymm0 has the popcount in the low 32 bits of each 64-bit lane.
        # Store 4 results (each as 64-bit, high 32 bits are zero)
        vmovdqu %ymm0, (%rdx)

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $1, %rcx
        jne     .Lvec_loop

    .Ltail:
        # Remaining elements = n % 4
        movq    %rdi, %rax
        andq    $3, %rax

        testq   %rax, %rax
        jz      .Ldone

        .Ltail_loop:
            movq    (%rsi), %rbx
            popcntq %rbx, %rbx
            movq    %rbx, (%rdx)
            addq    $8, %rsi
            addq    $8, %rdx
            decq    %rax
            jne     .Ltail_loop

    .Ldone:
        ret
    .size popcount, .-popcount
