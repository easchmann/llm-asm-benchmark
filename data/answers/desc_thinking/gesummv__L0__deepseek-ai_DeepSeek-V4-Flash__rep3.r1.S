    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    movq    %rsp, %rbp
    
    # Arguments:
    # rdi = n, xmm0 = alpha, xmm1 = beta, rcx = A, r8 = B, r9 = tmp
    # Stack: 16(%rbp) = x, 24(%rbp) = y
    
    # Save parameters
    movq    %rdi, %r12          # n
    movsd   %xmm0, -8(%rbp)     # alpha
    movsd   %xmm1, -16(%rbp)    # beta
    movq    %rcx, %r13          # A
    movq    %r8, %r14           # B
    movq    %r9, %r15           # tmp
    movq    16(%rbp), %rbx      # x
    movq    24(%rbp), %rcx      # y
    
    xorl    %eax, %eax          # i = 0
    
.Louter:
    cmpq    %r12, %rax
    jge     .Ldone
    
    # Clear accumulators
    vxorpd  %ymm10, %ymm10, %ymm10  # tmp_acc = 0
    vxorpd  %ymm11, %ymm11, %ymm11  # y_acc = 0
    
    xorl    %r10d, %r10d        # j = 0
    
.Linner:
    cmpq    %r12, %r10
    jge     .Linner_done
    
    # Compute offsets
    movq    %r10, %r11
    imulq   %r12, %r11          # j * n (for 2D indexing)
    addq    %rax, %r11          # i*n + j
    
    # Load A[i*n+j], B[i*n+j], x[j]
    movsd   (%r13,%r11,8), %xmm0   # A[i*n+j]
    movsd   (%r14,%r11,8), %xmm1   # B[i*n+j]
    movsd   (%rbx,%r10,8), %xmm2   # x[j]
    
    # tmp_acc += A[i*n+j] * x[j]
    mulsd   %xmm2, %xmm0
    vaddsd  %xmm0, %xmm10, %xmm10
    
    # y_acc += B[i*n+j] * x[j]
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm11, %xmm11
    
    incq    %r10
    jmp     .Linner
    
.Linner_done:
    # tmp[i] = tmp_acc
    vmovsd  %xmm10, (%r15,%rax,8)
    
    # y[i] = alpha * tmp[i] + beta * y_acc
    movsd   -8(%rbp), %xmm0     # alpha
    mulsd   %xmm10, %xmm0       # alpha * tmp_acc
    movsd   -16(%rbp), %xmm1    # beta
    mulsd   %xmm11, %xmm1       # beta * y_acc
    addsd   %xmm0, %xmm1        # alpha*tmp + beta*y
    vmovsd  %xmm1, (%rcx,%rax,8) # store y[i]
    
    incq    %rax
    jmp     .Louter
    
.Ldone:
    movq    %rbp, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    
    .size gesummv, .-gesummv
