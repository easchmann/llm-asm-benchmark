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

    mov     (%rsp), %r15      # dummy, not used - placeholder removed below
    mov     8(%rsp), %rax     # rax = y pointer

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
    ret

    .size spmv, .-spmv
