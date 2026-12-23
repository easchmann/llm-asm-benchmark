    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments (SysV AMD64):
    # rdi = nrows
    # rsi = ncols        (unused)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # y   = [rsp+8]  (7th argument, on stack at entry)

    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     40(%rsp), %rax     # rax = y pointer (adjusted for 4 pushes)

    xor     %r11, %r11        # r11 = i = 0

.Lrow_loop:
    cmp     %rdi, %r11
    jge     .Ldone

    mov     (%rdx,%r11,8), %r12     # r12 = rowptr[i]   (start)
    mov     8(%rdx,%r11,8), %r13    # r13 = rowptr[i+1] (end)

    pxor    %xmm0, %xmm0            # sum = 0.0

.Lnz_loop:
    cmp     %r13, %r12
    jge     .Lstore

    mov     (%rcx,%r12,8), %r14     # r14 = col[k]
    movsd   (%r8,%r12,8), %xmm1     # xmm1 = val[k]
    movsd   (%r9,%r14,8), %xmm2     # xmm2 = x[col[k]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r12
    jmp     .Lnz_loop

.Lstore:
    movsd   %xmm0, (%rax,%r11,8)    # y[i] = sum

    inc     %r11
    jmp     .Lrow_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size spmv, .-spmv
