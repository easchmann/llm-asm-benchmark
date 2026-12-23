    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments (SysV AMD64):
    # rdi = nrows
    # rsi = ncols (unused)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # y   = 8(%rsp)  (7th integer/pointer argument, passed on stack)

    push %r12
    push %r13
    push %r14

    mov 32(%rsp), %r11        # r11 = y pointer (adjusted for 3 pushes)

    xor %eax, %eax             # rax = i = 0

.Lrowloop:
    cmp %rax, %rdi
    jle .Lend                  # if nrows <= i, done

    mov (%rdx,%rax,8), %r10    # r10 = lo = rowptr[i]
    mov 8(%rdx,%rax,8), %r13   # r13 = hi = rowptr[i+1]

    xorpd %xmm0, %xmm0         # sum = 0.0
    mov %r10, %r12             # j = lo

.Linner:
    cmp %r12, %r13
    jle .Lstore                 # if hi <= j, inner loop done

    mov (%rcx,%r12,8), %r14    # idx = col[j]
    movsd (%r8,%r12,8), %xmm1  # xmm1 = val[j]
    movsd (%r9,%r14,8), %xmm2  # xmm2 = x[idx]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %r12
    jmp .Linner

.Lstore:
    movsd %xmm0, (%r11,%rax,8)  # y[i] = sum
    inc %rax
    jmp .Lrowloop

.Lend:
    pop %r14
    pop %r13
    pop %r12
    ret

    .size spmv, .-spmv
