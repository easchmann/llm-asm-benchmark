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

    # Zero hist array
    xor     %eax, %eax
    mov     %rcx, %rbx
    lea     (%rbx,%rdx,8), %r9
.Lzero_loop:
    cmp     %rbx, %r9
    jbe     .Lzero_done
    mov     %rax, (%rbx)
    add     $8, %rbx
    jmp     .Lzero_loop
.Lzero_done:

    # Restore hist pointer
    mov     %rcx, %rbx

    # Set up pointers and loop variables
    mov     %rsi, %r10              # data pointer
    mov     %rdi, %r11              # n
    mov     %rdx, %r12              # nbins

    # Process data in chunks of 8 using AVX2
    xor     %r13, %r13              # i = 0
    mov     %r11, %r14
    and     $-8, %r14               # n rounded down to multiple of 8

.Lvector_loop:
    cmp     %r13, %r14
    je      .Lvector_done

    vmovdqu (%r10,%r13,8), %ymm0

    # Extract 8 64-bit values and increment hist
    vpermq   $0x00, %ymm0, %ymm1    # not used, just for clarity
    # We'll extract manually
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

    # Scalar tail
    mov     %r11, %r15
    sub     %r14, %r15              # remaining elements

.Lscalar_loop:
    test    %r15, %r15
    jz      .Ldone
    mov     (%r10,%r13,8), %rax
    incq    (%rbx,%rax,8)
    inc     %r13
    dec     %r15
    jmp     .Lscalar_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size histogram, .-histogram
