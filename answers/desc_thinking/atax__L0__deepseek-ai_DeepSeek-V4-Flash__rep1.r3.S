.file "atax.S"
.text
.globl atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    # Prologue
    pushq %rbp
    movq  %rsp, %rbp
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
    xorl  %eax, %eax
    vxorpd %xmm0, %xmm0, %xmm0
.Lzero_loop:
    cmpq  %rax, %r13
    jle   .Lzero_done
    movsd %xmm0, (%rbx,%rax,8)
    incq  %rax
    jmp   .Lzero_loop
.Lzero_done:
    
    # Main loop over i
    xorq  %rbp, %rbp        # i = 0
.Li_loop:
    cmpq  %r12, %rbp
    jge   .Ldone_outer
    
    # Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    vxorpd %ymm0, %ymm0, %ymm0
    xorq  %r11, %r11        # j = 0
    
    # Vector loop over blocks of 4
    movq  %r13, %rax
    shrq  $2, %rax          # n/4
    testq %rax, %rax
    je    .Ltmp_remainder
    
    movq  %rbp, %rsi
    imulq %r13, %rsi        # i*n
    leaq  (%r14,%rsi,8), %rsi  # &A[i][0]
    
.Ltmp_vec_loop:
    vmovupd (%rsi,%r11,8), %ymm1
    vmovupd (%r15,%r11,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq  $4, %r11
    decq  %rax
    jnz   .Ltmp_vec_loop
    
    # Horizontal add: sum the 4 doubles in ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vpshufd $0x4e, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovsd %xmm0, (%r10,%rbp,8)  # store tmp[i]
    
    jmp   .Ltmp_stored
    
.Ltmp_remainder:
    # Handle remaining elements (n % 4)
    movq  %r13, %rax
    andq  $3, %rax
    testq %rax, %rax
    je    .Ltmp_stored
    
    movq  %rbp, %rsi
    imulq %r13, %rsi
    leaq  (%r14,%rsi,8), %rsi
    
.Ltmp_scalar_loop:
    movsd (%rsi,%r11,8), %xmm1
    movsd (%r15,%r11,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %r11
    decq  %rax
    jnz   .Ltmp_scalar_loop
    
    vmovsd %xmm0, (%r10,%rbp,8)
    
.Ltmp_stored:
    
    # Now compute y[j] += A[i*n+j] * tmp[i] for j=0..n-1
    vbroadcastsd (%r10,%rbp,8), %ymm7
    
    xorq  %r11, %r11        # j = 0
    movq  %r13, %rax
    shrq  $2, %rax          # n/4
    testq %rax, %rax
    je    .Ly_remainder
    
    movq  %rbp, %rsi
    imulq %r13, %rsi
    leaq  (%r14,%rsi,8), %rsi  # &A[i][0]
    
.Ly_vec_loop:
    vmovupd (%rsi,%r11,8), %ymm0
    vmovupd (%rbx,%r11,8), %ymm1
    vfmadd231pd %ymm7, %ymm0, %ymm1
    vmovupd %ymm1, (%rbx,%r11,8)
    addq  $4, %r11
    decq  %rax
    jnz   .Ly_vec_loop
    
    jmp   .Ly_stored
    
.Ly_remainder:
    movq  %r13, %rax
    andq  $3, %rax
    testq %rax, %rax
    je    .Ly_stored
    
    movq  %rbp, %rsi
    imulq %r13, %rsi
    leaq  (%r14,%rsi,8), %rsi
    
.Ly_scalar_loop:
    movsd (%rsi,%r11,8), %xmm0
    mulsd %xmm7, %xmm0
    movsd (%rbx,%r11,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rbx,%r11,8)
    incq  %r11
    decq  %rax
    jnz   .Ly_scalar_loop
    
.Ly_stored:
    
    # Next i
    incq  %rbp
    jmp   .Li_loop
    
.Ldone_outer:
    
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size atax, .-atax
