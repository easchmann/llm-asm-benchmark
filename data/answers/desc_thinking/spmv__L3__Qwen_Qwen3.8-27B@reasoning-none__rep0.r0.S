    .section .text
    .globl spmv
    .type spmv, @function

spmv:
    # System V ABI:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # [rsp] = y (7th arg, on stack)
    
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %rax
    
    movq    (%rsp), %r11          # y pointer (7th arg)
    movq    %rdi, %r12            # nrows
    movq    %rsi, %r13            # ncols
    movq    %rdx, %r14            # rowptr
    movq    %rcx, %r15            # col
    movq    %r8, %rbx             # val base
    movq    %r9, %r10             # x base
    
    # i = 0
    xorq    %rax, %rax            # row index i
    
    testq   %r12, %r12
    jle     .Ldone
    
    .Lrow_loop:
        # i is in %rax
        # rowptr[i]
        leaq    (, %rax, 8), %rcx
        addq    %r14, %rcx
        movq    (%rcx), %r8       # rowptr[i] in r8
        
        # rowptr[i+1]
        leaq    1(%rax), %rcx
        leaq    (, %rcx, 8), %rcx
        addq    %r14, %rcx
        movq    (%rcx), %r9       # rowptr[i+1] in r9
        
        # j = rowptr[i], end = rowptr[i+1]
        movq    %r8, %r8          # j start (already in r8)
        movq    %r9, %r13         # NO! r13 is ncols. Let me use different regs.
        
        # Let me use %r13 for end index, but I need to save ncols. 
        # Actually ncols is only needed for bounds checking which we don't strictly need since col indices are valid.
        # But let me save ncols to memory or use another approach.
        # Let me just use %r13 as a temp and not worry about ncols since col values are guaranteed valid.
        
        # Hmm, but I overwrote ncols. Let me push ncols to stack.
        # Actually, let me just not use ncols at all - we trust the data.
        
        # For each nonzero j from rowptr[i] to rowptr[i+1]-1:
        #   y[i] += val[j] * x[col[j]]
        
        # Initialize y[i] = 0.0
        xorpd   %xmm0, %xmm0
        
        # j = rowptr[i] (in r8), end = rowptr[i+1] (in r9)
        cmpq    %r9, %r8
        je      .Lstore_y
        
        .Lcol_loop:
            # Load col[j]
            leaq    (, %r8, 8), %rcx
            addq    %r15, %rcx
            movq    (%rcx), %r13      # col[j] in r13
            
            # Load x[col[j]]
            leaq    (, %r13, 8), %rcx
            addq    %r10, %rcx
            movsd   (%rcx), %xmm1     # x[col[j]]
            
            # Load val[j]
            leaq    (, %r8, 8), %rcx
            addq    %rbx, %rcx
            movsd   (%rcx), %xmm2     # val[j]
            
            # y[i] += val[j] * x[col[j]]
            mulsd   %xmm1, %xmm2
            addsd   %xmm2, %xmm0
            
            # j++
            addq    $1, %r8
            cmpq    %r9, %r8
            jl      .Lcol_loop
        
        .Lstore_y:
            # Store y[i]
            leaq    (, %rax, 8), %rcx
            addq    %r11, %rcx
            movsd   %xmm0, (%rcx)
            
            # i++
            addq    $1, %rax
            cmpq    %r12, %rax
            jl      .Lrow_loop
        
    .Ldone:
        popq    %rax
        popq    %r10
        popq    %r11
        popq    %rbx
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        ret

    .size spmv, .-spmv
