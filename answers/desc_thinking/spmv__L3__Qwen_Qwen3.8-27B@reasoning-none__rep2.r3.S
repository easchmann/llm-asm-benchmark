    .text
    .globl spmv
    .type spmv, @function

spmv:
    # System V x86-64 calling convention:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # [rsp+8] = y (stack argument, 7th parameter)
    
    # Save callee-saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    
    movq    %rsp, %rbp
    
    # Load y pointer from stack
    # At entry, rsp points to the saved r15 (last pushed).
    # The stack layout after pushes:
    #   [rbp-8]  = r11
    #   [rbp-16] = r15
    #   [rbp-24] = r14
    #   [rbp-32] = r13
    #   [rbp-40] = r12
    #   [rbp-48] = rbp
    #   [rbp-56] = return address
    #   [rbp-64] = y (7th argument)
    # But we set %rbp = %rsp after pushes, so %rbp points to the top of the saved registers.
    # The original stack top (where y is) is at %rbp - 48 (6 registers pushed before %rbp, plus %rbp itself = 7 slots)
    # Actually: push rbp, r12, r13, r14, r15, r11 = 6 pushes. Then movq %rsp, %rbp.
    # So %rbp points to the saved r11.
    # The return address is at %rbp+8.
    # The 7th argument (y) is at %rbp+8+8 = %rbp+16.
    
    movq    16(%rbp), %r11      # y pointer
    
    # Save arguments to callee-saved/other registers
    movq    %rdi, %r12          # nrows
    movq    %rdx, %r13          # rowptr
    movq    %rcx, %r14          # col
    movq    %r8, %r15           # val
    movq    %r9, %rax           # x
    
    # i = 0
    xorq    %rcx, %rcx          # row index i
    
.spmpv_row_loop:
    # Check if i < nrows
    cmpq    %rcx, %r12
    jge     .Lspmv_done
    
    # rowptr[i] and rowptr[i+1]
    movq    (%r13, %rcx, 8), %r8      # rowptr[i]
    leaq    8(%rcx), %rdx
    movq    (%r13, %rdx, 8), %rdx     # rowptr[i+1]
    
    # If rowptr[i] == rowptr[i+1], row is empty, y[i] = 0
    cmpq    %r8, %rdx
    je      .Lspmv_empty_row
    
    # Compute y[i] = sum of val[j] * x[col[j]] for j in [rowptr[i], rowptr[i+1])
    # j = rowptr[i]
    movq    %r8, %r8              # j (current index into val/col arrays)
    movq    %rdx, %rdx            # end = rowptr[i+1]
    
    # sum = 0.0
    xorps   %xmm0, %xmm0
    
    .Lspmv_inner:
        # Check if j < end
        cmpq    %r8, %rdx
        jge     .Lspmv_inner_done
        
        # Load col[j]
        movq    (%r14, %r8, 8), %rsi
        # Load val[j]
        movsd   (%r15, %r8, 8), %xmm1
        # Load x[col[j]]
        movsd   (%rax, %rsi, 8), %xmm2
        # Multiply
        mulsd   %xmm2, %xmm1
        # Add to sum
        addsd   %xmm1, %xmm0
        
        # j++
        addq    $1, %r8
        jmp     .Lspmv_inner
    
    .Lspmv_inner_done:
    # Store sum into y[i]
    movsd   %xmm0, (%r11, %rcx, 8)
    jmp     .Lspmv_next_row
    
    .Lspmv_empty_row:
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%r11, %rcx, 8)
    
    .Lspmv_next_row:
    addq    $1, %rcx
    jmp     .spmpv_row_loop
    
    .Lspmv_done:
    # Restore callee-saved registers
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size spmv, .-spmv
