    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Parameters (System V):
    #   rdi = nrows
    #   rsi = ncols
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   8(%rsp) = y   (stack argument)
    #
    # Compute: for i in [0, nrows): y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k]*x[col[k]]

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # After 5 pushes: rsp = rsp_entry - 40
    # y was at rsp_entry + 8  =>  y is at rsp + 48
    movq    48(%rsp), %r15          # r15 = y

    mov     %rdx, %rbx              # rbx = rowptr
    mov     %rcx, %r12              # r12 = col
    mov     %r8,  %r13              # r13 = val
    mov     %r9,  %r14              # r14 = x

    # Preserve nrows in rsi (we no longer need ncols)
    mov     %rdi, %rsi              # rsi = nrows

    xor     %ecx, %ecx              # i = 0
    test    %rsi, %rsi
    jle     .done

.Lrow:
    # r8 = rowptr[i] = kstart
    mov     (%rbx,%rcx,8), %r8
    # r9 = rowptr[i+1] = kend
    mov     8(%rbx,%rcx,8), %r9

    # sum = 0.0
    xorpd   %xmm0, %xmm0

    cmp     %r8, %r9
    jle     .Lstore                 # empty row -> sum = 0

.Lk:
    # rax = col[k]
    mov     (%r12,%r8,8), %rax
    # xmm1 = x[col[k]]
    movsd   (%r14,%rax,8), %xmm1
    # xmm1 = val[k] * x[col[k]]
    mulsd   (%r13,%r8,8), %xmm1
    # sum += xmm1
    addsd   %xmm1, %xmm0

    inc     %r8
    cmp     %r8, %r9
    jg      .Lk

.Lstore:
    movsd   %xmm0, (%r15,%rcx,8)    # y[i] = sum

    inc     %rcx
    cmp     %rsi, %rcx
    jl      .Lrow

.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spmv, .-spmv
