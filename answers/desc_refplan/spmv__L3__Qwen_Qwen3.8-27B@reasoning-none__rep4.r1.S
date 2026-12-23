.text
.globl spmv
.type spmv, @function
spmv:
    # Arguments (System V AMD64 ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rsp) = y

    # We need to be careful with registers. Let's use a frame pointer to safely access y.
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $8, %rsp       # make room for y pointer or just use stack directly

    # Load y from stack
    movq    16(%rbp), %r10  # y is at rbp+8 originally, but after push rbp and sub 8, y is at rbp+8

    # Now set up registers
    # rdi = nrows (counter)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # r10 = y

    xorl    %eax, %eax     # row index i = 0

.Louter:
    # k_start = rowptr[i]
    movq    (%rdx,%rax,8), %r13   # r13 = rowptr[i] = k
    # k_end = rowptr[i+1]
    movq    8(%rdx,%rax,8), %r14  # r14 = rowptr[i+1] = end

    # Initialize sum to 0.0
    xorps   %xmm0, %xmm0

    # Inner loop: for k = k_start to k_end-1
    #   sum += val[k] * x[col[k]]

.Linner:
    cmpq    %r14, %r13
    je      .Linner_done

    # col_idx = col[k]
    movq    (%rcx,%r13,8), %r11   # r11 = col[k]

    # val_k = val[k]
    movsd   (%r8,%r13,8), %xmm1   # xmm1 = val[k]

    # x_val = x[col[k]]
    movsd   (%r9,%r11,8), %xmm2   # xmm2 = x[col[k]]

    # sum += val[k] * x[col[k]]
    mulsd   %xmm2, %xmm1           # xmm1 = val[k] * x[col[k]]
    addsd   %xmm1, %xmm0           # xmm0 += xmm1

    incq    %r13
    jmp     .Linner

.Linner_done:
    # y[i] = sum
    movsd   %xmm0, (%r10,%rax,8)

    # Next row
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Louter

    movq    %rbp, %rsp
    popq    %rbp
    ret

.size spmv, .-spmv
