    .globl spmv
    .type spmv, @function
spmv:
    # Args: %rdi=nrows, %rsi=ncols, %rdx=rowptr, %rcx=col, %r8=val, %r9=x, y at 8(%rsp)
    
    # Save callee-saved registers
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbp
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    
    # Load args
    movq    %rdi, %r12        # nrows
    movq    %rsi, %r13        # ncols
    movq    %rdx, %r14        # rowptr
    movq    %rcx, %r15        # col
    movq    %r8,  %r10        # val
    movq    %r9,  %r11        # x
    movq    72(%rsp), %rbx    # y
    
    # Outer loop: i from 0 to nrows-1
    xorl    %eax, %eax
    
    .Lrow:
    cmpq    %rax, %r12
    jge     .Lend
    
    # rowptr[i] and rowptr[i+1]
    movq    (%r14, %rax, 8), %rcx
    movq    8(%r14, %rax, 8), %rdx
    
    # Inner loop: k from rcx to rdx-1
    movq    %rcx, %r9
    xorpd   %xmm0, %xmm0
    
    .Linner:
    cmpq    %rdx, %r9
    jge     .Linner_end
    
    movq    (%r15, %r9, 8), %r8      # col[k]
    movsd   (%r11, %r8, 8), %xmm1    # x[col[k]]
    movsd   (%r10, %r9, 8), %xmm2    # val[k]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    
    incq    %r9
    jmp     .Linner
    
    .Linner_end:
    movsd   %xmm0, (%rbx, %rax, 8)
    
    incq    %rax
    jmp     .Lrow
    
    .Lend:
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %rbp
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret
