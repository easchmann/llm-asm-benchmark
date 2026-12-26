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

    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Load y from stack. After pushing 5 registers (8*5=40 bytes),
    # the original stack pointer is at rbp+0. The argument y is at original rsp+8.
    # After push, original rsp is at rbp. So y is at rbp+8.
    movq    8(%rbp), %r10  # r10 = y

    # Now set up registers
    # rdi = nrows (counter)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # r10 = y

    # Use r12 as row index i
    xorl    %r12d, %r12d   # row index i = 0

.Louter:
    # k_start = rowptr[i]
    # rowptr is long (8 bytes), so offset = i*8
    movq    (%rdx,%r12,8), %r13   # r13 = rowptr[i] = k
    # k_end = rowptr[i+1]
    movq    8(%rdx,%r12,8), %r14  # r14 = rowptr[i+1] = end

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
    movsd   %xmm0, (%r10,%r12,8)

    # Next row
    incq    %r12
    cmpq    %rdi, %r12
    jl      .Louter

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size spmv, .-spmv
