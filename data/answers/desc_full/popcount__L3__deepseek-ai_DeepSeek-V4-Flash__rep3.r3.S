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
    
    xorl    %ecx, %ecx             # loop index (4 at a time)

    # Preload masks
    vmovdqa .Lmask55(%rip), %ymm3
    vmovdqa .Lmask33(%rip), %ymm4
    vmovdqa .Lmask0f(%rip), %ymm5

.Lloop4:
    vmovdqu (%rsi,%rcx,8), %ymm1       # load 4 ulongs

    # Standard bit-twiddling popcount for 64-bit values:
    # x = x - ((x >> 1) & 0x5555555555555555)
    # x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    # x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f
    # Then multiply by 0x0101010101010101 and take high 56 bits (use 32-bit multiply trick)

    # Step 1: x = x - ((x >> 1) & 0x5555555555555555)
    vpsrlq  $1, %ymm1, %ymm7
    vpand   %ymm3, %ymm7, %ymm7
    vpsubq  %ymm7, %ymm1, %ymm1

    # Step 2: x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    vpand   %ymm4, %ymm1, %ymm7
    vpsrlq  $2, %ymm1, %ymm1
    vpand   %ymm4, %ymm1, %ymm1
    vpaddq  %ymm7, %ymm1, %ymm1

    # Step 3: x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f
    vpsrlq  $4, %ymm1, %ymm7
    vpaddq  %ymm7, %ymm1, %ymm1
    vpand   %ymm5, %ymm1, %ymm1

    # Step 4: Extract counts using SSE2-style multiplication
    # Since we need 64-bit results, process each 64-bit lane separately
    # Extract low and high 32-bit halves
    vpshufd $0x88, %ymm1, %ymm6     # low 32 bits of each lane -> positions 0,2,4,6
    vpshufd $0xDD, %ymm1, %ymm7     # high 32 bits of each lane -> positions 1,3,5,7

    # Multiply each 32-bit part by 0x01010101 (using vpmulld)
    vpbroadcastd .Lmask01_32(%rip), %ymm0
    vpmulld %ymm0, %ymm6, %ymm6
    vpmulld %ymm0, %ymm7, %ymm7

    # Shift right by 24 to get the count
    vpsrld  $24, %ymm6, %ymm6
    vpsrld  $24, %ymm7, %ymm7

    # Combine into 64-bit results
    # Put high 32-bit result into position 1 of each lane
    vpslld  $32, %ymm7, %ymm7
    vpor    %ymm7, %ymm6, %ymm1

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

.Ltail_loop:
    movq    (%rsi,%rcx,8), %r10   # load one ulong
    popcntq %r10, %r11
    movq    %r11, (%rdx,%rcx,8)   # store
    incq    %rcx
    decq    %r8
    jnz     .Ltail_loop

.Ldone:
    ret

.size popcount, .-popcount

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
.Lmask01_32:
    .long 0x01010101
