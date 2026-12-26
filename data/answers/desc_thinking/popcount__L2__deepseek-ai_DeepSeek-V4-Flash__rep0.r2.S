    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V: rdi = n, rsi = a, rdx = counts
    xor     %rcx, %rcx              # loop counter i = 0
    
.Lloop:
    # Load a[i]
    movq    (%rsi,%rcx,8), %rax     # load 64-bit value

    # Population count using SWAR technique (64-bit)
    # Step 1: count bits in pairs
    movq    %rax, %r8
    shrq    $1, %r8
    andq    $0x5555555555555555, %r8
    subq    %r8, %rax               # rax = (x & 0x5555...) + ((x>>1) & 0x5555...)

    # Step 2: count bits in groups of 4
    movq    %rax, %r8
    shrq    $2, %r8
    andq    $0x3333333333333333, %r8
    andq    $0x3333333333333333, %rax
    addq    %r8, %rax               # rax = sum in 4-bit groups

    # Step 3: count bits in groups of 8
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    andq    $0x0F0F0F0F0F0F0F0F, %rax

    # Step 4: multiply by 0x0101010101010101 to sum bytes
    movq    %rax, %r8
    imulq   $0x0101010101010101, %r8, %r8
    
    # Extract top byte (bits 56-63) which holds the total sum
    shrq    $56, %r8

    # Store result to counts[i]
    movq    %r8, (%rdx,%rcx,8)

    # Increment loop counter
    inc     %rcx
    cmp     %rdi, %rcx              # compare with n
    jl      .Lloop
    
    ret

    .size popcount, .-popcount
