.globl popcount
.text

popcount:
    # System V AMD64:
    # rdi = n, rsi = a, rdx = counts
    xor     %eax, %eax              # i = 0
    
    # Process 4 elements at a time with AVX2
    cmp     $4, %rdi
    jl      .Lscalar_loop

    .p2align 4
.Lvector_loop:
    vmovdqu (%rsi,%rax,8), %ymm0
    
    # Use nibble lookup table for popcount
    vmovdqa .Lpopcnt_table(%rip), %ymm1
    
    # Low nibbles
    vpand   .Lmask_low(%rip), %ymm0, %ymm2
    # High nibbles
    vpsrlq  $4, %ymm0, %ymm3
    vpand   .Lmask_low(%rip), %ymm3, %ymm3
    
    # Lookup
    vpshufb %ymm2, %ymm1, %ymm2
    vpshufb %ymm3, %ymm1, %ymm3
    
    # Sum nibble counts
    vpaddb  %ymm3, %ymm2, %ymm2
    
    # Sum bytes within each 64-bit lane using SADBW
    vpxor   %ymm4, %ymm4, %ymm4
    vpsadbw %ymm4, %ymm2, %ymm2
    
    # Store result
    vmovdqu %ymm2, (%rdx,%rax,8)
    
    add     $4, %rax
    cmp     %rdi, %rax
    jl      .Lvector_loop
    
    # Tail scalar loop
.Lscalar_loop:
    cmp     %rdi, %rax
    jge     .Ldone
    
    movq    (%rsi,%rax,8), %rcx
    
    # Popcount via bit manipulation (corrected with proper suffixes)
    movq    %rcx, %r8
    shrq    $1, %r8
    andq    $0x5555555555555555, %r8
    subq    %r8, %rcx
    
    movq    %rcx, %r8
    shrq    $2, %r8
    andq    $0x3333333333333333, %r8
    andq    $0x3333333333333333, %rcx
    addq    %r8, %rcx
    
    movq    %rcx, %r8
    shrq    $4, %r8
    addq    %r8, %rcx
    andq    $0x0F0F0F0F0F0F0F0F, %rcx
    
    imulq   $0x0101010101010101, %rcx, %rcx
    shrq    $56, %rcx
    
    movq    %rcx, (%rdx,%rax,8)
    inc     %rax
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.section .rodata
.p2align 4
.Lpopcnt_table:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

.Lmask_low:
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
    .byte 0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F,0x0F
