.globl histogram
.section .text
.align 16
histogram:
    # rdi = n (count)
    # rsi = data (input array)
    # rdx = nbins (number of bins)
    # rcx = hist (output array)

    # Clear hist array to zero
    testq   %rdx, %rdx
    jle     .L_clear_done
    xorl    %eax, %eax
    vxorps  %ymm0, %ymm0, %ymm0       # zero vector for stores
    movq    %rdx, %r8                 # r8 = remaining bins
    movq    %rcx, %r9                 # r9 = hist pointer
.L_clear_loop:
    cmpq    $4, %r8
    jl      .L_clear_scalar
    vmovdqu %ymm0, (%r9)
    addq    $32, %r9
    subq    $4, %r8
    jmp     .L_clear_loop
.L_clear_scalar:
    testq   %r8, %r8
    je      .L_clear_done
    movq    %rax, (%r9)
    addq    $8, %r9
    decq    %r8
    jmp     .L_clear_scalar
.L_clear_done:

    # Main histogram loop
    testq   %rdi, %rdi
    je      .L_done

    movq    %rsi, %r8                 # r8 = data pointer
    movq    %rdi, %r9                 # r9 = remaining elements

    # Check if nbins <= 1 (special case: all indices are 0)
    cmpq    $1, %rdx
    jle     .L_single_bin

.L_main_loop:
    # Load 4 data elements
    vmovdqu (%r8), %ymm1
    addq    $32, %r8
    subq    $4, %r9

    # Extract 4 indices to xmm registers, then move to general purpose registers
    vpextrq $0, %xmm1, %rax
    vpextrq $1, %xmm1, %r10
    vpextrq $2, %xmm1, %r11
    vpextrq $3, %xmm1, %r12

    # Increment hist bins
    incq    (%rcx,%rax,8)
    incq    (%rcx,%r10,8)
    incq    (%rcx,%r11,8)
    incq    (%rcx,%r12,8)

    cmpq    $0, %r9
    jg      .L_main_loop

    # Process remaining 0-3 elements
    je      .L_done
    negq    %r9                       # r9 was negative, make positive (1, 2, or 3)
.L_scalar_loop:
    movq    (%r8), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %r8
    decq    %r9
    jne     .L_scalar_loop

.L_done:
    vzeroupper
    ret

.L_single_bin:
    # All data values are 0, just count them
    addq    %rdi, (%rcx)
    jmp     .L_done
