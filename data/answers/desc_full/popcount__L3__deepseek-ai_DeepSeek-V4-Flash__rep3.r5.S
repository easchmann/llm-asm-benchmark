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
    # Then multiply by 0x0101010101010101 and take high 56 bits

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

    # Step 4: Horizontal sum of bytes - use vpsadbw (sum absolute differences)
    # This computes byte-level sums across each 64-bit lane
    vpxor   %ymm2, %ymm2, %ymm2   # zero
    vpsadbw %ymm2, %ymm1, %ymm1   # sum of bytes in each 64-bit lane -> 16-bit results

    # Now we have 16-bit sums, but we need 64-bit results
    # Extract the byte sums and place them in the right positions
    vpunpckhqdq %ymm1, %ymm1, %ymm6   # high 128-bit halves
    vpaddw  %ymm6, %ymm1, %ymm1       # combine
        
    # Store 4 results (as 16-bit, but we need long)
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
    # Count bits in r10 using scalar popcount algorithm
    movq    %r10, %r11
    shrq    $1, %r11
    movabsq $0x5555555555555555, %rax
    andq    %rax, %r11
    subq    %r11, %r10
    
    movq    %r10, %r11
    movabsq $0x3333333333333333, %rax
    andq    %rax, %r11
    shrq    $2, %r10
    andq    %rax, %r10
    addq    %r11, %r10
    
    movq    %r10, %r11
    shrq    $4, %r11
    addq    %r11, %r10
    movabsq $0x0f0f0f0f0f0f0f0f, %rax
    andq    %rax, %r10
    
    movabsq $0x0101010101010101, %rax
    imulq   %rax, %r10
    shrq    $56, %r10
    
    movq    %r10, (%rdx,%rcx,8)   # store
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
