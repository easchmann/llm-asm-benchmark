    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Preserve callee-saved registers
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

    # Save hist pointer in rbx
    mov     %rcx, %rbx

    # Zero hist array
    xor     %eax, %eax
    mov     %rdx, %r8
    lea     (%rbx,%r8,8), %r9
.Lzero_loop:
    cmp     %rbx, %r9
    jae     .Lzero_done
    mov     %rax, (%rbx)
    add     $8, %rbx
    jmp     .Lzero_loop
.Lzero_done:

    # Restore hist pointer
    mov     %rcx, %rbx

    # Set up pointers and loop variables
    mov     %rsi, %r10              # data pointer
    mov     %rdi, %r11              # n
    mov     %rdx, %r12              # nbins (unused but keep)

    # Process data in chunks of 4 using AVX2
    xor     %r13, %r13              # i = 0
    mov     %r11, %r14
    and     $-4, %r14               # n rounded down to multiple of 4

.Lvector_loop:
    cmp     %r13, %r14
    jge     .Lvector_done

    vmovdqu (%r10,%r13,8), %ymm0
    vpextrq %xmm0, %ymm0, 0
    mov     %rax, %r15
    incq    (%rbx,%r15,8)
    vpextrq %xmm0, %ymm0, 1
    mov     %rax, %r15
    incq    (%rbx,%r15,8)
    vpextrq %xmm0, %ymm0, 2
    mov     %rax, %r15
    incq    (%rbx,%r15,8)
    vpextrq %xmm0, %ymm0, 3
    mov     %rax, %r15
    incq    (%rbx,%r15,8)

    add     $4, %r13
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
