    .text
    .globl spmv
    .type spmv,@function
spmv:
    # Arguments (SysV AMD64):
    # rdi = nrows
    # rsi = ncols   (unused)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # y (7th arg) is on the stack at [rsp+8] at function entry (before any push)

    movq 8(%rsp), %r10        # r10 = y pointer
    push %rbx                 # callee-saved register used for col index

    xorl %r11d, %r11d         # r11 = i = 0
    testq %rdi, %rdi
    jle .Ldone                # (not expected per spec, but safe)

.Lrowloop:
    movq (%rdx,%r11,8), %rax      # rax = start = rowptr[i]
    movq 8(%rdx,%r11,8), %rsi     # rsi = end   = rowptr[i+1]
    xorpd %xmm0, %xmm0            # sum = 0.0
    cmpq %rsi, %rax
    jge .Lstore

.Lnnzloop:
    movq (%rcx,%rax,8), %rbx      # idx = col[j]
    movsd (%r8,%rax,8), %xmm1     # v = val[j]
    movsd (%r9,%rbx,8), %xmm2     # xv = x[idx]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    cmpq %rsi, %rax
    jl .Lnnzloop

.Lstore:
    movsd %xmm0, (%r10,%r11,8)    # y[i] = sum
    incq %r11
    cmpq %rdi, %r11
    jl .Lrowloop

.Ldone:
    pop %rbx
    ret

    .size spmv, .-spmv
