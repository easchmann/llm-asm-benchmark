.text
.globl gesummv
.type gesummv, @function

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y
    
    movq    %rdi, %r10          # r10 = n
    movq    %rsi, %r11          # r11 = A
    movq    %rdx, %r12          # r12 = B
    movq    %rcx, %r13          # r13 = tmp
    movq    %r8, %r14           # r14 = x
    movq    %r9, %r15           # r15 = y
    
    # Move alpha and beta to registers for later use
    movsd   %xmm0, %xmm8        # xmm8 = alpha
    movsd   %xmm1, %xmm9        # xmm9 = beta
    
    # First compute tmp = A*x
    xorl    %eax, %eax          # i = 0
.Lrow_loop_A:
    cmpq    %r10, %rax
    jge     .Ldone_A
    
    xorpd   %xmm0, %xmm0        # sum = 0.0
    xorl    %ecx, %ecx          # j = 0
    movq    %r11, %rdx          # A_row = A
    imulq   %r10, %rax          # offset = i*n
    leaq    (%rdx,%rax,8), %rdx # A_row = A + i*n*8 (row pointer)
    movq    %r10, %rax          # restore i in rax
    
.Lcol_loop_A:
    cmpq    %r10, %rcx
    jge     .Lstore_tmp
    
    # Load A[i][j] and x[j]
    movsd   (%rdx,%rcx,8), %xmm1 # A[i][j]
    movsd   (%r14,%rcx,8), %xmm2 # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rcx
    jmp     .Lcol_loop_A
    
.Lstore_tmp:
    movsd   %xmm0, (%r13,%rax,8) # tmp[i] = sum
    incq    %rax
    jmp     .Lrow_loop_A
    
.Ldone_A:
    # Now compute y = alpha * tmp + beta * (B*x)
    xorl    %eax, %eax          # i = 0
.Lrow_loop_B:
    cmpq    %r10, %rax
    jge     .Ldone
    
    # First compute B*x for row i
    xorpd   %xmm0, %xmm0        # bx_sum = 0.0
    xorl    %ecx, %ecx          # j = 0
    movq    %r12, %rdx          # B_row = B
    imulq   %r10, %rax          # offset = i*n
    leaq    (%rdx,%rax,8), %rdx # B_row = B + i*n*8 (row pointer)
    movq    %r10, %rax          # restore i in rax
    
.Lcol_loop_B:
    cmpq    %r10, %rcx
    jge     .Lcombine
    
    # Load B[i][j] and x[j]
    movsd   (%rdx,%rcx,8), %xmm1 # B[i][j]
    movsd   (%r14,%rcx,8), %xmm2 # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rcx
    jmp     .Lcol_loop_B
    
.Lcombine:
    # y[i] = alpha * tmp[i] + beta * bx_sum
    movsd   (%r13,%rax,8), %xmm1 # tmp[i]
    mulsd   %xmm8, %xmm1         # alpha * tmp[i]
    mulsd   %xmm9, %xmm0         # beta * bx_sum
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15,%rax,8) # y[i] = result
    
    incq    %rax
    jmp     .Lrow_loop_B

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gesummv, .-gesummv
