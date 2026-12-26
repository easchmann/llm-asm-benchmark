    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V: rdi = n, rsi = a, rdx = counts
    xor     %ecx, %ecx              # loop counter i = 0
    
.Lloop:
    # Load a[i]
    vmovq   (%rsi,%rcx,8), %xmm0    # load 64-bit value
    vmovq   %xmm0, %xmm1            # copy for second operand
    
    # Population count using SWAR (SIMD Within A Register) technique
    # First step: masked shift and add pairs of bits
    vpsrlq  $1, %xmm0, %xmm0        # shift right by 1
    vpand   .Lmask01(%rip), %xmm0, %xmm0   # mask with 0x5555555555555555
    vpsubb  %xmm0, %xmm1, %xmm1     # subtract gives count of 1s in pairs
    
    # Second step: count groups of 4 bits
    vmovdqa %xmm1, %xmm0            # copy
    vpsrlq  $2, %xmm0, %xmm0        # shift right by 2
    vpand   .Lmask03(%rip), %xmm0, %xmm0   # mask with 0x3333333333333333
    vpand   .Lmask03(%rip), %xmm1, %xmm1   # mask with 0x3333333333333333
    vpaddq  %xmm0, %xmm1, %xmm1     # add
    
    # Third step: count groups of 8 bits
    vmovdqa %xmm1, %xmm0            # copy
    vpsrlq  $4, %xmm0, %xmm0        # shift right by 4
    vpaddq  %xmm0, %xmm1, %xmm1     # add
    vpand   .Lmask0f(%rip), %xmm1, %xmm1   # mask with 0x0F0F0F0F0F0F0F0F
    
    # Multiply by 0x0101010101010101 to sum bytes
    vpmullq .Lmask01byte(%rip), %xmm1, %xmm1
    
    # Extract upper 64 bits (the sum is in the top 8 bits)
    vpsrlq  $56, %xmm1, %xmm0
    vmovq   %xmm0, (%rdx,%rcx,8)    # store to counts[i]
    
    # Increment loop counter
    inc     %rcx
    cmp     %rdi, %rcx              # compare with n
    jl      .Lloop
    
    ret
    
    .section .rodata
    .align 16
.Lmask01:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.Lmask03:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.Lmask0f:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
.Lmask01byte:
    .quad 0x0101010101010101
    .quad 0x0101010101010101
    .size popcount, .-popcount
