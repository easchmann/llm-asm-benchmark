    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    
    movq    %rdi, %r10          # r10 = n
    movq    %r9, %r11           # r11 = A
    
    xorl    %r12d, %r12d        # i = 0
    
.Louter_i:
    cmpq    %r10, %r12
    jge     .Ldone
    
    # Compute row_ptr = A + i*n
    movq    %r11, %r13
    movq    %r12, %rax
    imulq   %r10, %rax          # i*n
    addq    %rax, %r13          # r13 = A + i*n
    
    # Initialize accumulators
    vxorpd  %xmm0, %xmm0, %xmm0 # sum1 = 0
    vxorpd  %xmm1, %xmm1, %xmm1 # sum2 = 0
    
    xorl    %r14d, %r14d        # j = 0
    
.Linner_j:
    cmpq    %r10, %r14
    jge     .Linner_done
    
    # Load A[i*n + j]
    movsd   (%r13,%r14,8), %xmm2
    
    # Load y_1[j] and multiply
    movsd   (%rcx,%r14,8), %xmm3
    mulsd   %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0  # sum1 += A[i,j] * y_1[j]
    
    # Compute A[j,i] = A + j*n + i
    movq    %r11, %rax
    movq    %r14, %rbx
    imulq   %r10, %rbx          # j*n
    addq    %rbx, %rax
    movq    %r12, %rbx
    shlq    $3, %rbx            # i*8
    addq    %rbx, %rax          # rax = A + j*n + i
    
    # Load A[j,i] and multiply with y_2[j]
    movsd   (%rax), %xmm2
    movsd   (%r8,%r14,8), %xmm3
    mulsd   %xmm2, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1  # sum2 += A[j,i] * y_2[j]
    
    incq    %r14
    jmp     .Linner_j
    
.Linner_done:
    # Add to x1[i] and x2[i]
    movsd   (%rsi,%r12,8), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    movsd   %xmm0, (%rsi,%r12,8)
    
    movsd   (%rdx,%r12,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    movsd   %xmm1, (%rdx,%r12,8)
    
    incq    %r12
    jmp     .Louter_i
    
.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size mvt, .-mvt
