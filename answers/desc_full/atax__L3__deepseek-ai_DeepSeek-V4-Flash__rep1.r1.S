    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save parameters in callee-saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # x
    movq    %r8, %rbx           # y
    movq    %r9, %r10           # tmp

    # First: tmp = A * x
    xorq    %r11, %r11          # row index i = 0
.Lrow_loop:
    cmpq    %r12, %r11
    jge     .Lrow_done

    # Process row i of A
    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator
    xorq    %rax, %rax           # col index j = 0
    
.Lcol_loop:
    cmpq    %r13, %rax
    jge     .Lcol_done
    
    # Check if we can process 4 elements at once
    cmpq    %r13, %rax
    jge     .Lcol_scalar
    
    # Compute offset: A[i*n + j] * 8 bytes
    movq    %r11, %rcx
    imulq   %r13, %rcx          # rcx = i*n
    addq    %rax, %rcx          # rcx = i*n + j
    
    # Vector load A and x
    vmovupd (%r14,%rcx,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    
    # Multiply and accumulate
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    
    addq    $4, %rax
    jmp     .Lcol_loop

.Lcol_scalar:
    movq    %r11, %rcx
    imulq   %r13, %rcx
    addq    %rax, %rcx
    
    movsd   (%r14,%rcx,8), %xmm1
    movsd   (%r15,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    
    incq    %rax
    jmp     .Lcol_loop

.Lcol_done:
    # Horizontal sum of ymm0 into lowest double
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%r10,%r11,8)   # tmp[i] = sum
    
    incq    %r11
    jmp     .Lrow_loop

.Lrow_done:
    # Second: y = A^T * tmp
    xorq    %r11, %r11          # output index j = 0
.Lout_loop:
    cmpq    %r13, %r11
    jge     .Lout_done

    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator
    xorq    %rax, %rax           # row index i = 0

.Lout_inner:
    cmpq    %r12, %rax
    jge     .Lout_inner_done
    
    # Compute A[i*n + j] for this j
    movq    %rax, %rcx
    imulq   %r13, %rcx          # rcx = i*n
    addq    %r11, %rcx          # rcx = i*n + j
    
    movsd   (%r14,%rcx,8), %xmm1   # A[i*n + j]
    movsd   (%r10,%rax,8), %xmm2   # tmp[i]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    
    incq    %rax
    jmp     .Lout_inner

.Lout_inner_done:
    vmovsd  %xmm0, (%rbx,%r11,8)   # y[j] = sum
    
    incq    %r11
    jmp     .Lout_loop

.Lout_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
