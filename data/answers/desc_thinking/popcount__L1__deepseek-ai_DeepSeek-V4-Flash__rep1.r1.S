    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Arguments:
    #   rdi = n
    #   rsi = a
    #   rdx = counts
    
    # Vectorized popcount using AVX2
    # We process 4 unsigned longs (256 bits) at a time
    
    xorq    %rcx, %rcx          # counter i = 0
    
    # Precompute masks for popcount
    vmovdqa .Lmask1(%rip), %ymm0    # 0x5555555555555555
    vmovdqa .Lmask2(%rip), %ymm1    # 0x3333333333333333
    vmovdqa .Lmask3(%rip), %ymm2    # 0x0f0f0f0f0f0f0f0f
    vmovdqa .Lmask4(%rip), %ymm3    # 0x00ff00ff00ff00ff
    vmovdqa .Lmask5(%rip), %ymm4    # 0x0000ffff0000ffff
    vmovdqa .Lmask6(%rip), %ymm5    # 0x00000000ffffffff
    
.Lloop:
    cmpq    %rcx, %rdi
    jle     .Ldone
    
    # Check if we can process 4 at once
    movq    %rdi, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lscalar
    
    # Load 4 unsigned longs
    vmovdqu (%rsi, %rcx, 8), %ymm6
    
    # Popcount for each 64-bit lane
    vpand    %ymm6, %ymm0, %ymm7       # x & 0x5555...
    vpsrlq   $1, %ymm6, %ymm8
    vpand    %ymm8, %ymm0, %ymm8       # (x >> 1) & 0x5555...
    vpaddq   %ymm8, %ymm7, %ymm7       # tmp1 = (x & mask1) + ((x>>1) & mask1)
    
    vpand    %ymm7, %ymm1, %ymm8       # tmp1 & mask2
    vpsrlq   $2, %ymm7, %ymm9
    vpand    %ymm9, %ymm1, %ymm9       # (tmp1 >> 2) & mask2
    vpaddq   %ymm9, %ymm8, %ymm8       # tmp2 = (tmp1 & mask2) + ((tmp1>>2) & mask2)
    
    vpand    %ymm8, %ymm2, %ymm9       # tmp2 & mask3
    vpsrlq   $4, %ymm8, %ymm10
    vpand    %ymm10, %ymm2, %ymm10     # (tmp2 >> 4) & mask3
    vpaddq   %ymm10, %ymm9, %ymm9      # tmp3 = (tmp2 & mask3) + ((tmp2>>4) & mask3)
    
    vpand    %ymm9, %ymm3, %ymm10      # tmp3 & mask4
    vpsrlq   $8, %ymm9, %ymm11
    vpand    %ymm11, %ymm3, %ymm11     # (tmp3 >> 8) & mask4
    vpaddq   %ymm11, %ymm10, %ymm10    # tmp4 = (tmp3 & mask4) + ((tmp3>>8) & mask4)
    
    vpand    %ymm10, %ymm4, %ymm11     # tmp4 & mask5
    vpsrlq   $16, %ymm10, %ymm12
    vpand    %ymm12, %ymm4, %ymm12     # (tmp4 >> 16) & mask5
    vpaddq   %ymm12, %ymm11, %ymm11    # tmp5 = (tmp4 & mask5) + ((tmp4>>16) & mask5)
    
    vpand    %ymm11, %ymm5, %ymm12     # tmp5 & mask6
    vpsrlq   $32, %ymm11, %ymm13
    vpand    %ymm13, %ymm5, %ymm13     # (tmp5 >> 32) & mask6
    vpaddq   %ymm13, %ymm12, %ymm12    # final count in each lane
    
    # Store results
    vmovdqu  %ymm12, (%rdx, %rcx, 8)
    
    addq     $4, %rcx
    jmp      .Lloop
    
.Lscalar:
    # Process remaining elements one at a time
    movq     (%rsi, %rcx, 8), %rax
    popcnt   %rax, %rax
    movq     %rax, (%rdx, %rcx, 8)
    incq     %rcx
    jmp      .Lloop
    
.Ldone:
    vzeroupper
    ret
    
    .section .rodata
    .align 32
.Lmask1:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.Lmask2:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.Lmask3:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
.Lmask4:
    .quad 0x00ff00ff00ff00ff
    .quad 0x00ff00ff00ff00ff
    .quad 0x00ff00ff00ff00ff
    .quad 0x00ff00ff00ff00ff
.Lmask5:
    .quad 0x0000ffff0000ffff
    .quad 0x0000ffff0000ffff
    .quad 0x0000ffff0000ffff
    .quad 0x0000ffff0000ffff
.Lmask6:
    .quad 0x00000000ffffffff
    .quad 0x00000000ffffffff
    .quad 0x00000000ffffffff
    .quad 0x00000000ffffffff
    
    .size popcount, .-popcount
