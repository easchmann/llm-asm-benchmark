    .text
    .globl popcount
    .type popcount, @function

    # 256-bit constants for AVX2 popcount
    .align 32
.Lmask1:
    .quad   0x5555555555555555
    .quad   0x5555555555555555
    .quad   0x5555555555555555
    .quad   0x5555555555555555
.Lmask2:
    .quad   0x3333333333333333
    .quad   0x3333333333333333
    .quad   0x3333333333333333
    .quad   0x3333333333333333
.Lmask3:
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
.Lmask6:
    .quad   0x3F
    .quad   0x3F
    .quad   0x3F
    .quad   0x3F

popcount:
    # System V AMD64 ABI:
    #   %rdi = n
    #   %rsi = a (const unsigned long*)
    #   %rdx = counts (long*)

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = a (pointer)
    movq    %rdx, %r14      # r14 = counts (pointer)

    # Check if n == 0
    testq   %r12, %r12
    jle     .Lpopcount_done

    # Compute the number of full groups of 4 and the remainder
    movq    %r12, %rax
    andq    $3, %rax        # rax = n % 4 (tail)
    movq    %rax, %rbx      # rbx = tail count
    shrq    $2, %r12        # r12 = n / 4 (number of full groups)

    # Load AVX2 masks into YMM registers
    # ymm0 will be used for data, ymm1 for temp
    vmovdqu %ymm1, .Lmask1(%rip)   # ymm1 = 0x5555555555555555 repeated
    # We'll load other masks as needed or keep them in memory

    # Main loop: process 4 elements at a time using AVX2
    testq   %r12, %r12
    jz      .Lpopcount_tail

.Lpopcount_main_loop:
    # Load 4 unsigned long values (32 bytes) from a
    vmovdqu %ymm0, (%r13)

    # Compute popcount using standard parallel bit count algorithm
    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    vpsrlq  $1, %ymm0, %ymm1       # ymm1 = x >> 1
    vpand   .Lmask1(%rip), %ymm1, %ymm1   # ymm1 = (x >> 1) & 0x5555...
    vpsubq  %ymm1, %ymm0, %ymm0    # ymm0 = x - ((x >> 1) & 0x5555...)

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    vpsrlq  $2, %ymm0, %ymm1       # ymm1 = x >> 2
    vpand   .Lmask2(%rip), %ymm1, %ymm1   # ymm1 = (x >> 2) & 0x3333...
    vpand   .Lmask2(%rip), %ymm0, %ymm0   # ymm0 = x & 0x3333...
    vpaddd  %ymm1, %ymm0, %ymm0    # ymm0 = (x & 0x3333...) + ((x >> 2) & 0x3333...)

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    vpsrlq  $4, %ymm0, %ymm1       # ymm1 = x >> 4
    vpaddd  %ymm1, %ymm0, %ymm0    # ymm0 = x + (x >> 4)
    vpand   .Lmask3(%rip), %ymm0, %ymm0   # ymm0 = (x + (x >> 4)) & 0x0F0F...

    # Step 4: x = x + (x >> 8)
    vpsrlq  $8, %ymm0, %ymm1       # ymm1 = x >> 8
    vpaddd  %ymm1, %ymm0, %ymm0    # ymm0 = x + (x >> 8)

    # Step 5: x = x + (x >> 16)
    vpsrlq  $16, %ymm0, %ymm1      # ymm1 = x >> 16
    vpaddd  %ymm1, %ymm0, %ymm0    # ymm0 = x + (x >> 16)

    # Step 6: x = x + (x >> 32)
    vpsrlq  $32, %ymm0, %ymm1      # ymm1 = x >> 32
    vpaddd  %ymm1, %ymm0, %ymm0    # ymm0 = x + (x >> 32)

    # Mask to get only the low 6 bits (popcount is at most 64)
    vpand   .Lmask6(%rip), %ymm0, %ymm0

    # Store the results to counts (32 bytes = 4 * 64-bit values)
    vmovdqu %ymm0, (%r14)

    # Advance pointers
    addq    $32, %r13
    addq    $32, %r14

    decq    %r12
    jg      .Lpopcount_main_loop

.Lpopcount_tail:
    # Handle the remaining (tail) elements using scalar popcount
    testq   %rbx, %rbx
    jz      .Lpopcount_done

.Lpopcount_tail_loop:
    # Load one unsigned long
    movq    (%r13), %rax

    # Scalar popcount using the same algorithm
    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    $0x5555555555555555, %rcx
    subq    %rcx, %rax

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movq    %rax, %rcx
    andq    $0x3333333333333333, %rcx
    movq    %rax, %rdx
    shrq    $2, %rdx
    andq    $0x3333333333333333, %rdx
    addq    %rdx, %rcx
    movq    %rcx, %rax

    # Step 3: x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    $0x0F0F0F0F0F0F0F0F, %rax

    # Step 4: x = x + (x >> 8)
    movq    %rax, %rcx
    shrq    $8, %rcx
    addq    %rcx, %rax

    # Step 5: x = x + (x >> 16)
    movq    %rax, %rcx
    shrq    $16, %rcx
    addq    %rcx, %rax

    # Step 6: x = x + (x >> 32)
    movq    %rax, %rcx
    shrq    $32, %rcx
    addq    %rcx, %rax
    andq    $0x3F, %rax

    # Store result
    movq    %rax, (%r14)

    # Advance
    addq    $8, %r13
    addq    $8, %r14
    decq    %rbx
    jg      .Lpopcount_tail_loop

.Lpopcount_done:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
