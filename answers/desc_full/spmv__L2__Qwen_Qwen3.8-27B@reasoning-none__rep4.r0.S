    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Save caller-saved registers we need
    # Args: 
    #   %rdi = nrows
    #   %rsi = ncols  
    #   %rdx = rowptr
    #   %rcx = col
    #   %r8  = val
    #   %r9  = x
    #   [rsp+8] = y
    #
    # Move to callee-saved or dedicated registers
    movq  8(%rsp), %r10       # r10 = y
    movq  %rdi, %r11         # r11 = nrows
    movq  %rdx, %r13         # r13 = rowptr
    movq  %rcx, %r14         # r14 = col
    movq  %r8,  %r15         # r15 = val
    # r9 = x (keep in r9)
    # We'll use rax for loop index, rcx/rdx/rsi as scratch

    # Loop over rows
    xorl  %eax, %eax         # i = 0
    testq %r11, %r11
    je    .fn_done

.row_loop:
    # i = %eax (or %rax)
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
    # x[col_j] = *(r9 + rdx * 8)
    leaq   (%r9, %rdx, 8), %rdx    # rdx = address of x[col[j]]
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
    movsd  %xmm0, (%r10, %rax, 8)
    
    incq   %rax
    cmpq   %r11, %rax
    jl     .row_loop

.fn_done:
    ret

    .size spmv, .-spmv
