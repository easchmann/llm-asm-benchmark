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
    # Save all callee-saved registers we will modify: rbp, rbx, r12-r15
    
    pushq  %rbp
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15
    
    # Save arguments to callee-saved registers
    movq   %rdi, %r12           # r12 = nrows
    movq   %rdx, %r13           # r13 = rowptr
    movq   %rcx, %r14           # r14 = col
    movq   %r8,  %r15           # r15 = val
    movq   8(%rsp), %r11        # r11 = y (y was at [rsp+8] before pushes, now at [rsp+8+5*8]=[rsp+48])
    # Wait, after 6 pushes, rsp has moved down by 6*8=48 bytes.
    # Original y was at [rsp+8]. Now it's at [rsp+8+48] = [rsp+56]? 
    # Let me recalculate: before pushes, y is at [rsp+8].
    # After 6 pushes (48 bytes), the original [rsp] is now at [rsp+48].
    # So original [rsp+8] is now at [rsp+48+8] = [rsp+56].
    
    movq   56(%rsp), %r11       # r11 = y

    # r12 = nrows
    # r13 = rowptr
    # r14 = col
    # r15 = val
    # r9  = x
    # r11 = y
    
    # Outer loop: i from 0 to nrows-1
    testq  %r12, %r12
    je     .fn_done

    xorl   %eax, %eax           # i = 0

.row_loop:
    # i = %eax
    # Compute rowptr[i] and rowptr[i+1]
    movq   (%r13, %rax, 8), %rcx   # rcx = rowptr[i]
    leaq   1(%rax), %rdx
    movq   (%r13, %rdx, 8), %r8    # r8 = rowptr[i+1]
    
    # Initialize accumulator for y[i]
    xorps  %xmm0, %xmm0            # xmm0 = 0.0

    # If row is empty (rcx >= r8), just store 0.0
    cmpq   %r8, %rcx
    jge    .store_y

    # Inner loop: j from rcx to r8-1
    movq   %rcx, %rsi              # rsi = j

.noz_loop:
    # j = %rsi
    # Get column index: col[j]
    movq   (%r14, %rsi, 8), %rdx   # rdx = col[j]
    
    # Get x[col[j]]
    leaq   (%r9, %rdx, 8), %rdx    # rdx = &x[col[j]]
    movsd  (%rdx), %xmm1           # xmm1 = x[col[j]]
    
    # Get val[j]
    movsd  (%r15, %rsi, 8), %xmm2  # xmm2 = val[j]
    
    # Multiply and accumulate
    mulsd  %xmm1, %xmm2            # xmm2 = val[j] * x[col[j]]
    addsd  %xmm2, %xmm0            # xmm0 += val[j] * x[col[j]]
    
    incq   %rsi
    cmpq   %r8, %rsi
    jl     .noz_loop

.store_y:
    # Store y[i] = xmm0
    movsd  %xmm0, (%r11, %rax, 8)
    
    # Next row
    incq   %rax
    cmpq   %r12, %rax
    jl     .row_loop

.fn_done:
    # Restore callee-saved registers
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

    .size spmv, .-spmv
