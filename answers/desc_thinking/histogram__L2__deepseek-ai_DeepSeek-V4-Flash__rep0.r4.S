    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Arguments:
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # Zero hist array: hist[b] = 0 for b in [0, nbins)
    xor     %eax, %eax
    mov     %rcx, %rbx          # ptr
    mov     %rdx, %r12          # count
    test    %r12, %r12
    jle     .Lzero_done         # nbins >= 1 per spec, but safe
.Lzero_loop:
    mov     %rax, (%rbx)
    add     $8, %rbx
    dec     %r12
    jnz     .Lzero_loop
.Lzero_done:

    # Set up main loop
    mov     %rcx, %rbx          # hist pointer
    mov     %rsi, %r10          # data pointer
    mov     %rdi, %r11          # n
    xor     %r13, %r13          # i = 0

    # Process in chunks of 8 if n >= 8
    mov     %r11, %r14
    shr     $3, %r14
    shl     $3, %r14            # n rounded down to multiple of 8
    xor     %r15, %r15

.Lvector_loop:
    cmp     %r13, %r14
    jge     .Lvector_done

    vmovdqu (%r10,%r13,8), %ymm0

    # Extract 8 indices and increment hist (fast path)
    vpermq   $0x00, %ymm0, %ymm1    # not used, just for alignment

    vmovq    %xmm0, %rax
    incq     (%rbx,%rax,8)
    vpextrq  $1, %xmm0, %rax
    incq     (%rbx,%rax,8)
    vpextrq  $2, %xmm0, %rax
    incq     (%rbx,%rax,8)
    vpextrq  $3, %xmm0, %rax
    incq     (%rbx,%rax,8)

    vextracti128 $1, %ymm0, %xmm1
    vmovq    %xmm1, %rax
    incq     (%rbx,%rax,8)
    vpextrq  $1, %xmm1, %rax
    incq     (%rbx,%rax,8)
    vpextrq  $2, %xmm1, %rax
    incq     (%rbx,%rax,8)
    vpextrq  $3, %xmm1, %rax
    incq     (%rbx,%rax,8)

    add     $8, %r13
    jmp     .Lvector_loop
.Lvector_done:

    # Scalar tail for remaining elements
    mov     %r11, %r15
    sub     %r14, %r15          # remaining = n - (n & ~7)

.Lscalar_loop:
    test    %r15, %r15
    jz      .Ldone
    mov     (%r10,%r13,8), %rax
    incq    (%rbx,%rax,8)
    inc     %r13
    dec     %r15
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper                  # clear upper YMM state before returning
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size histogram, .-histogram
