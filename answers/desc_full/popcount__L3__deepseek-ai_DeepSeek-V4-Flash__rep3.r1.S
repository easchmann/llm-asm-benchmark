    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n, rsi = a, rdx = counts
    testq   %rdi, %rdi
    jle     .Ldone          # if n <= 0, return

    # Process 4 elements at a time using AVX2
    movq    %rdi, %r8       # r8 = original n (for scalar tail)
    shrq    $2, %r8         # r8 = n / 4
    je      .Lscalar_tail   # if fewer than 4 elements, go scalar
    
    vpxor   %ymm0, %ymm0, %ymm0   # zero (not strictly needed, kept for clarity)
    xorl    %ecx, %ecx             # loop index (4 at a time)

.Lloop4:
    vmovdqu (%rsi,%rcx,8), %ymm1       # load 4 ulongs
    vmovdqu (%rsi,%rcx,8), %ymm2       # copy (unused, removed in a later pass)

    # Standard bit-twiddling popcount:
    # x = x - ((x >> 1) & 0x5555555555555555)
    # x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    # x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f
    # x = (x * 0x0101010101010101) >> 56

    vmovdqa .Lmask55(%rip), %ymm3
    vmovdqa .Lmask33(%rip), %ymm4
    vmovdqa .Lmask0f(%rip), %ymm5
    vmovdqa .Lmask01(%rip), %ymm6

    # Step 1
    vpsrlq  $1, %ymm1, %ymm7
    vpand   %ymm3, %ymm7, %ymm7
    vpsubq  %ymm7, %ymm1, %ymm1

    # Step 2
    vpand   %ymm4, %ymm1, %ymm7
    vpsrlq  $2, %ymm1, %ymm1
    vpand   %ymm4, %ymm1, %ymm1
    vpaddq  %ymm7, %ymm1, %ymm1

    # Step 3
    vpsrlq  $4, %ymm1, %ymm7
    vpaddq  %ymm7, %ymm1, %ymm1
    vpand   %ymm5, %ymm1, %ymm1

    # Step 4
    vpmullq %ymm6, %ymm1, %ymm1

    # Extract high 8 bits of each 64-bit lane
    vpsrlq  $56, %ymm1, %ymm1

    # Store 4 results
    vmovdqu %ymm1, (%rdx,%rcx,8)

    addq    $4, %rcx
    decq    %r8
    jnz     .Lloop4

.Lscalar_tail:
    # Process remaining 0-3 elements
    movq    %rdi, %r8
    andq    $3, %r8            # n % 4
    je      .Ldone

    # rcx already holds the index of the next element (4*k)
    xorl    %eax, %eax         # not used, kept for clarity

.Ltail_loop:
    movq    (%rsi,%rcx,8), %r10   # load one ulong
    popcntq %r10, %r11
    movq    %r11, (%rdx,%rcx,8)   # store
    incq    %rcx
    decq    %r8
    jnz     .Ltail_loop

.Ldone:
    ret

.section .rodata
.align 32
.Lmask55:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.Lmask33:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.Lmask0f:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
.Lmask01:
    .quad 0x0101010101010101
    .quad 0x0101010101010101
    .quad 0x0101010101010101
    .quad 0x0101010101010101

.size popcount, .-popcount
