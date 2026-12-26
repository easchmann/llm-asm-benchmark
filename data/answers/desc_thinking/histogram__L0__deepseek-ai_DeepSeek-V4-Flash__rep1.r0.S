    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments:
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Zero out hist array
    xor     %eax, %eax
    mov     %rdx, %r8          # r8 = nbins
    test    %r8, %r8
    jz      .Ldone_zero
    
    # Vectorized zeroing for bins (4 at a time with AVX2)
    mov     %r8, %r9
    shr     $2, %r9            # r9 = nbins / 4
    test    %r9, %r9
    jz      .Lzero_scalar
    
    vpxor   %ymm0, %ymm0, %ymm0
    xor     %r10, %r10
.Lzero_vec:
    vmovdqu %ymm0, (%rcx,%r10,8)
    add     $4, %r10
    dec     %r9
    jnz     .Lzero_vec
    
    # Clear remaining bins (0-3)
    mov     %r8, %r9
    and     $3, %r9
    test    %r9, %r9
    jz      .Ldone_zero
    xor     %r10, %r10
.Lzero_scalar_loop:
    movq    $0, (%rcx,%r10,8)
    inc     %r10
    dec     %r9
    jnz     .Lzero_scalar_loop
    jmp     .Ldone_zero
    
.Lzero_scalar:
    xor     %r10, %r10
.Lzero_scalar_loop2:
    movq    $0, (%rcx,%r10,8)
    inc     %r10
    cmp     %r8, %r10
    jl      .Lzero_scalar_loop2

.Ldone_zero:
    # Now compute histogram via loop
    xor     %r11, %r11         # i = 0
    test    %rdi, %rdi
    jz      .Ldone
    
    # Main loop
.Lloop:
    mov     (%rsi,%r11,8), %rax   # rax = data[i]
    incq    (%rcx,%rax,8)          # hist[data[i]]++
    inc     %r11                    # i++
    cmp     %rdi, %r11
    jl      .Lloop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size histogram, .-histogram
