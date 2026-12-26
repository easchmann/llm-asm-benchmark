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
    
    # Save registers we will clobber
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Load arguments into callee-saved or temp registers
    movq    %rdi, %r12            # nrows
    # ncols is %rsi, we may not need it explicitly but keep in mind
    movq    %rdx, %r13            # rowptr
    movq    %rcx, %r14            # col
    movq    %r8, %r15             # val
    movq    %r9, %rbx             # x
    movq    (%rsp), %r11          # y pointer (7th arg)
    
    # i = 0
    xorq    %rax, %rax            # row index i
    
    # Check if nrows <= 0 (shouldn't happen per spec, but safe)
    cmpq    $0, %r12
    jle     .Ldone
    
    .Lrow_loop:
        # i is in %rax
        # Compute rowptr[i] and rowptr[i+1]
        
        # rowptr[i]
        leaq    (, %rax, 8), %rcx
        addq    %r13, %rcx
        movq    (%rcx), %r8       # rowptr[i] in r8
        
        # rowptr[i+1]
        leaq    1(%rax), %rcx
        leaq    (, %rcx, 8), %rcx
        addq    %r13, %rcx
        movq    (%rcx), %r9       # rowptr[i+1] in r9
        
        # j = rowptr[i], end = rowptr[i+1]
        # r8 = start, r9 = end
        
        # Initialize y[i] = 0.0
        xorpd   %xmm0, %xmm0
        
        # Check if row is empty
        cmpq    %r9, %r8
        je      .Lstore_y
        
        # We'll use %r10 as index j
        movq    %r8, %r10         # j = start
        
        .Lcol_loop:
            # Load col[j]
            leaq    (, %r10, 8), %rcx
            addq    %r14, %rcx
            movq    (%rcx), %r11     # col[j] in r11 - wait, r11 is y! Bad.
            
            # Let me re-plan registers:
            # r12 = nrows
            # r13 = rowptr
            # r14 = col
            # r15 = val
            # rbx = x
            # r11 = y (saved at top)
            # rax = i
            # rcx = temp
            # r8 = rowptr[i]
            # r9 = rowptr[i+1]
            # r10 = j
            # We need another register for col[j]
            
            # Let me use %rdi for col[j] temporarily? No, we saved rbx etc.
            # Actually, let me just use %rcx for the index and compute addresses carefully.
            
            # Reload col[j]
            leaq    (, %r10, 8), %rcx
            addq    %r14, %rcx
            movq    (%rcx), %rdi     # col[j] in rdi
            
            # Load x[col[j]]
            leaq    (, %rdi, 8), %rcx
            addq    %rbx, %rcx
            movsd   (%rcx), %xmm1     # x[col[j]]
            
            # Load val[j]
            leaq    (, %r10, 8), %rcx
            addq    %r15, %rcx
            movsd   (%rcx), %xmm2     # val[j]
            
            # y[i] += val[j] * x[col[j]]
            mulsd   %xmm1, %xmm2
            addsd   %xmm2, %xmm0
            
            # j++
            addq    $1, %r10
            cmpq    %r9, %r10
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
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

    .size spmv, .-spmv
