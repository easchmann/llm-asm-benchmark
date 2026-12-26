.file "atax.S"
.text
.globl atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments
    movq  %rdi, %r12        # m
    movq  %rsi, %r13        # n
    movq  %rdx, %r14        # A
    movq  %rcx, %r15        # x
    movq  %r8,  %rbx        # y
    movq  %r9,  %r10        # tmp
    
    # Zero y[0..n-1]
    xorq  %rax, %rax
    vxorpd %xmm0, %xmm0, %xmm0
.Lzero_loop:
    cmpq  %r13, %rax
    jge   .Lzero_done
    movsd %xmm0, (%rbx,%rax,8)
    incq  %rax
    jmp   .Lzero_loop
.Lzero_done:
    
    # Main loop over i
    xorq  %rbp, %rbp        # i = 0
.Li_loop:
    cmpq  %r12, %rbp
    jge   .Ldone_outer
    
    # Compute address of A[i][0]
    movq  %rbp, %r11
    imulq %r13, %r11        # i*n
    leaq  (%r14,%r11,8), %r11  # &A[i][0]
    
    # Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    vxorpd %ymm0, %ymm0, %ymm0
    xorq  %rcx, %rcx        # j = 0
    
    # Vector loop over blocks of 4
    movq  %r13, %rdx
    shrq  $2, %rdx          # n/4
    testq %rdx, %rdx
    je    .Ltmp_remainder
    
.Ltmp_vec_loop:
    vmovupd (%r11,%rcx,8), %ymm1
    vmovupd (%r15,%rcx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq  $4, %rcx
    decq  %rdx
    jnz   .Ltmp_vec_loop
    
    # Horizontal add: sum the 4 doubles in ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vshufpd $0x1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovsd %xmm0, (%r10,%rbp,8)  # store tmp[i]
    
    jmp   .Ltmp_stored
    
.Ltmp_remainder:
    # Handle remaining elements (n % 4)
    movq  %r13, %rdx
    andq  $3, %rdx
    testq %rdx, %rdx
    je    .Ltmp_stored
    
.Ltmp_scalar_loop:
    movsd (%r11,%rcx,8), %xmm1
    movsd (%r15,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %rcx
    decq  %rdx
    jnz   .Ltmp_scalar_loop
    
    vmovsd %xmm0, (%r10,%rbp,8)
    
.Ltmp_stored:
    
    # Now compute y[j] += A[i*n+j] * tmp[i] for j=0..n-1
    vbroadcastsd (%r10,%rbp,8), %ymm7
    
    xorq  %rcx, %rcx        # j = 0
    movq  %r13, %rdx
    shrq  $2, %rdx          # n/4
    testq %rdx, %rdx
    je    .Ly_remainder
    
.Ly_vec_loop:
    vmovupd (%r11,%rcx,8), %ymm0
    vmovupd (%rbx,%rcx,8), %ymm1
    vfmadd231pd %ymm7, %ymm0, %ymm1
    vmovupd %ymm1, (%rbx,%rcx,8)
    addq  $4, %rcx
    decq  %rdx
    jnz   .Ly_vec_loop
    
    jmp   .Ly_stored
    
.Ly_remainder:
    movq  %r13, %rdx
    andq  $3, %rdx
    testq %rdx, %rdx
    je    .Ly_stored
    
.Ly_scalar_loop:
    movsd (%r11,%rcx,8), %xmm0
    mulsd %xmm7, %xmm0
    movsd (%rbx,%rcx,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rbx,%rcx,8)
    incq  %rcx
    decq  %rdx
    jnz   .Ly_scalar_loop
    
.Ly_stored:
    
    # Next i
    incq  %rbp
    jmp   .Li_loop
    
.Ldone_outer:
    
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size atax, .-atax
