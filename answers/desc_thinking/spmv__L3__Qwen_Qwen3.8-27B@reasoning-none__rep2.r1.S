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
    # %rsp - 8  = y (stack argument, 7th parameter)
    
    # Save callee-saved registers we use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    movq    %rsp, %rbp
    
    # Load y pointer from stack
    movq    8(%rbp), %r10       # y pointer
    
    # %rdi = nrows
    # %rsi = ncols (not directly needed for the loop but keep)
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %r10 = y
    
    # We'll iterate over each row
    # For each row i, y[i] = sum over j in [rowptr[i], rowptr[i+1]) of val[j] * x[col[j]]
    
    # Move arguments to dedicated registers
    movq    %rdi, %r12          # nrows
    movq    %rdx, %r13          # rowptr
    movq    %rcx, %r14          # col
    movq    %r8, %r15           # val
    movq    %r9, %r11           # x
    
    # i = 0
    xorq    %rax, %rax          # row index i
    
.spmpv_row_loop:
    # Check if i < nrows
    cmpq    %rax, %r12
    jge     .Lspmv_done
    
    # rowptr[i] and rowptr[i+1]
    movq    (%r13, %rax, 8), %rcx      # rowptr[i]
    leaq    8(%rax), %rdx
    movq    (%r13, %rdx, 8), %rdx     # rowptr[i+1]
    
    # If rowptr[i] == rowptr[i+1], row is empty, y[i] = 0
    cmpq    %rcx, %rdx
    je      .Lspmv_empty_row
    
    # Otherwise, compute y[i] = sum of val[j] * x[col[j]] for j in [rowptr[i], rowptr[i+1])
    # We can unroll or just do a simple loop
    # Let's do a simple loop with SIMD where possible
    
    # j = rowptr[i]
    movq    %rcx, %r8              # j (current index into val/col arrays)
    movq    %rdx, %r9              # end = rowptr[i+1]
    
    # sum = 0.0
    xorps   %xmm0, %xmm0
    xorps   %xmm1, %xmm1
    
    .Lspmv_inner:
        # Check if j < end
        cmpq    %r8, %r9
        jge     .Lspmv_inner_done
        
        # Load val[j]
        movsd   (%r15, %r8, 8), %xmm2
        # Load col[j]
        movq    (%r14, %r8, 8), %r11
        # Load x[col[j]]
        movsd   (%r11, %r11, 8), %xmm3
        # Multiply
        mulsd   %xmm3, %xmm2
        # Add to sum
        addsd   %xmm2, %xmm0
        
        # j++
        addq    $1, %r8
        jmp     .Lspmv_inner
    
    .Lspmv_inner_done:
    # Store sum into y[i]
    movsd   %xmm0, (%r10, %rax, 8)
    jmp     .Lspmv_next_row
    
    .Lspmv_empty_row:
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%r10, %rax, 8)
    
    .Lspmv_next_row:
    addq    $1, %rax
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
