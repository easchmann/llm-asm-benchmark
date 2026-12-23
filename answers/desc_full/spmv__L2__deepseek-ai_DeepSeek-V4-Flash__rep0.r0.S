    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments:
    #   rdi = nrows
    #   rsi = ncols
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   Stack: y at 8(%rsp)

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp

    movq    %rdi, %r14            # nrows
    movq    %rsi, %r15            # ncols
    movq    %rdx, %rbx            # rowptr
    movq    %rcx, %rbp            # col
    movq    %r8, %r12             # val
    movq    %r9, %r13             # x
    movq    8(%rsp), %r11         # y (after push, offset may vary but we pushed 6 regs + sub 8, so 56+8 = 64? Let's compute carefully)
    # Actually after 6 pushes (48 bytes) + subq 8 => stack pointer is 56 bytes below entry.
    # Original return address at 8(%rsp) before push? Wait:
    # At entry, rsp points to return address.
    # After 6 pushes, rsp = entry_rsp - 48. Then subq 8 -> rsp = entry_rsp - 56.
    # So y is at entry_rsp + 8 = (rsp + 56) + 8 = rsp + 64.
    movq    64(%rsp), %r11        # y pointer

    # Zero out y
    xorl    %eax, %eax
    testq   %r14, %r14
    jz      .Ldone
    movq    %r11, %rdi
    movq    %r14, %rcx
    rep stosq                     # but we need to use stosq with rax=0, rdi, rcx; this uses rdi and rcx which we clobbered. Save.
    # Actually we can't call memset because it's internal. Instead zero with loop or use vector.
    # Better: zero using AVX instructions.
    movq    %r11, %rdi
    xorl    %eax, %eax
    movq    %r14, %rcx
    pxor    %xmm0, %xmm0
.Lzero_loop:
    testq   %rcx, %rcx
    jz      .Lzero_done
    movq    $16, %rdx
    cmpq    %rdx, %rcx
    jle     .Lzero_small
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Lzero_loop
.Lzero_small:
    movq    %rcx, %rdx
.Lzero_small_loop:
    testq   %rdx, %rdx
    jz      .Lzero_done
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rdx
    jmp     .Lzero_small_loop
.Lzero_done:
    # Now process rows
    xorl    %eax, %eax            # row index i = 0
.Lrow_loop:
    cmpq    %r14, %rax
    jge     .Lall_done

    # Load rowptr[i] and rowptr[i+1]
    movq    (%rbx,%rax,8), %rsi   # start = rowptr[i]
    movq    8(%rbx,%rax,8), %rdi  # end = rowptr[i+1]

    # Initialize sum = 0.0
    xorpd   %xmm0, %xmm0

    # Loop over nonzeros from start to end-1
.L_col_loop:
    cmpq    %rdi, %rsi
    jge     .L_row_done

    # Load column index and value
    movq    (%rbp,%rsi,8), %rdx   # col[j]
    movsd   (%r12,%rsi,8), %xmm1  # val[j]
    movsd   (%r13,%rdx,8), %xmm2  # x[col[j]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rsi
    jmp     .L_col_loop

.L_row_done:
    # Store sum to y[i]
    movsd   %xmm0, (%r11,%rax,8)

    incq    %rax
    jmp     .Lrow_loop

.Lall_done:
.Ldone:
    addq    $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
