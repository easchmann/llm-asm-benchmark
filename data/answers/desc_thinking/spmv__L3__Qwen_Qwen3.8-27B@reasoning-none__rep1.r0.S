    .text
    .globl spmv
    .type spmv, @function

    # void spmv(long nrows, long ncols, const long *rowptr, const long *col, 
    #           const double *val, const double *x, double *y)
    #
    # Arguments:
    #   %rdi = nrows
    #   %rsi = ncols
    #   %rdx = rowptr
    #   %rcx = col
    #   %r8  = val
    #   %r9  = x
    #   stack+8 = y (after prologue pushes)

    .p2align 4
spmv:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    mov    %rsp, %rbp

    # After 6 pushes (6*8=48 bytes), y is at %rsp + 48
    mov    48(%rsp), %r10        # r10 = y (callee-saved? No, r10 is caller-saved)
    # Hmm, I should use a callee-saved register for y. Let me use r13.
    # But r13 is already used for rowptr. Let me reassign.
    
    # Let me plan registers:
    # Callee-saved available: rbx, r12, r13, r14, r15, rbp
    # I'll use:
    #   r13 = rowptr
    #   r14 = col
    #   r15 = val
    #   rbx = x
    #   r12 = y
    #   r11 = nrows
    #   Caller-saved for temps: rax, rcx, rdi, rsi, rdx, r8, r9, r10
    
    mov    48(%rsp), %r12        # r12 = y
    mov    %rdi, %r11           # r11 = nrows
    mov    %rdx, %r13           # r13 = rowptr
    mov    %rcx, %r14           # r14 = col
    mov    %r8,  %r15           # r15 = val
    mov    %r9,  %rbx           # rbx = x

    mov    $0, %rax             # rax = i (row counter)
    test   %r11, %r11
    jle    .Lspmv_done

.Lspmv_outer:
    # rowptr[i] and rowptr[i+1]
    lea    (%r13, %rax, 8), %rcx   # rcx = &rowptr[i]
    mov    (%rcx), %r8             # r8 = rowptr[i] = start
    mov    8(%rcx), %r9            # r9 = rowptr[i+1] = end

    xorpd  %xmm0, %xmm0           # accumulator = 0.0

    mov    %r8, %r10              # r10 = k (inner loop counter)
    cmp    %r9, %r8
    jge    .Lspmv_next_row

.Lspmv_inner:
    # col[k]
    lea    (%r14, %r10, 8), %rcx  # rcx = &col[k]
    movslq (%rcx), %rcx           # rcx = col[k]
    
    # x[col[k]]
    movsd  (%rbx, %rcx, 8), %xmm1  # xmm1 = x[col[k]]
    
    # val[k]
    lea    (%r15, %r10, 8), %rcx  # rcx = &val[k]
    movsd  (%rcx), %xmm2          # xmm2 = val[k]
    
    # Accumulate: xmm0 += x[col[k]] * val[k]
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %r10
    cmp    %r9, %r10
    jl     .Lspmv_inner

    # Store y[i] = accumulator
    movsd  %xmm0, (%r12, %rax, 8)

.Lspmv_next_row:
    inc    %rax
    cmp    %r11, %rax
    jl     .Lspmv_outer

.Lspmv_done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size spmv, .-spmv
