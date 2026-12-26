    .text
    .globl spmv
    .type spmv, @function

spmv:
    # System V AMD64 ABI:
    #   %rdi = nrows
    #   %rsi = ncols
    #   %rdx = rowptr
    #   %rcx = col
    #   %r8  = val
    #   %r9  = x
    #   [rsp+8] = y
    #
    # We need to save y, and use callee-saved registers carefully.
    # Save the pointer to y in a callee-saved register.
    
    movq  8(%rsp), %r11         # r11 = y
    movq  %rdi, %r12            # r12 = nrows
    
    # We'll use:
    #   r12 = nrows
    #   r13 = rowptr
    #   r14 = col
    #   r15 = val
    #   r9  = x (already in r9)
    #   r11 = y
    #
    # Scratch: rax, rcx, rdx, rsi, r8, rbx, rbp
    # We need to save rbx and rbp if we use them.
    
    movq  %rdx, %r13            # r13 = rowptr
    movq  %rcx, %r14            # r14 = col
    movq  %r8,  %r15            # r15 = val
    # r9 = x, r11 = y, r12 = nrows
    
    # Save callee-saved registers we might clobber: rbx, rbp, r12, r13, r14, r15
    # Actually we already moved into r12-r15, so we need to save r12, r13, r14, r15
    # and also rbx and rbp if we use them. Let's save rbx and rbp to be safe,
    # but actually we can avoid using them. Let's just save what we modify.
    # We're modifying r12, r13, r14, r15 - these are callee-saved, so we must restore them.
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Now do the computation
    xorl  %eax, %eax            # i = 0
    testq %r12, %r12
    je    .fn_done

.row_loop:
    # i = %eax
    # rowptr[i]
    movq  (%r13, %rax, 8), %rcx     # rcx = rowptr[i]
    leaq  1(%rax), %rdx
    movq  (%r13, %rdx, 8), %r8      # r8 = rowptr[i+1]
    
    # y[i] = 0.0 initially
    xorps  %xmm0, %xmm0             # xmm0 = 0.0

    # If rcx >= r8, row is empty, y[i] = 0.0
    cmpq   %rcx, %r8
    jge    .store_y

    # j goes from rcx to r8-1
    movq   %rcx, %rsi               # rsi = j

.noz_loop:
    # j = %rsi
    # col_j = col[j], col is long* at r14
    movq   (%r14, %rsi, 8), %rdx    # rdx = col[j]
    # x_val = x[col_j], x is at r9
    leaq   (%r9, %rdx, 8), %rdx     # rdx = address of x[col[j]]
    movsd  (%rdx), %xmm1            # xmm1 = x[col[j]]
    # val_j = val[j], val is double* at r15
    movsd  (%r15, %rsi, 8), %xmm2   # xmm2 = val[j]
    mulsd  %xmm1, %xmm2             # xmm2 = val[j] * x[col[j]]
    addsd  %xmm2, %xmm0             # xmm0 += val[j] * x[col[j]]
    
    incq   %rsi
    cmpq   %r8, %rsi
    jl     .noz_loop

.store_y:
    # y[i] = xmm0
    movsd  %xmm0, (%r11, %rax, 8)
    
    incq   %rax
    cmpq   %r12, %rax
    jl     .row_loop

.fn_done:
    # Restore callee-saved registers
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

    .size spmv, .-spmv
