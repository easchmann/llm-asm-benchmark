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
    
    # Zero y[0..n-1]
    xorl  %eax, %eax
    testq %r13, %r13
    jle   .Lzero_done
.Lzero_loop:
    movsd %xmm0, (%rbx,%rax,8)
    incq  %rax
    cmpq  %rax, %r13
    jg    .Lzero_loop
.Lzero_done:
    
    # Main loop over i
    xorl  %r9d, %r9d        # i = 0 (using r9 for tmp base)
.Li_loop:
    cmpq  %r9, %r12
    jge   .Ldone_outer
    
    # tmp[i] = 0.0
    movsd %xmm0, (%r9,%r9,0)   # tmp[i] = 0 (r9 is already tmp base)
    # Actually tmp is r9, so set tmp[i]=0
    movq  %r9, %r10
    movsd %xmm0, (%r10)
    
    # Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    xorl  %r11d, %r11d     # j = 0
    vxorpd %ymm0, %ymm0, %ymm0
    testq %r13, %r13
    jle   .Ltmp_done
    
    # Vector loop over blocks of 4
    movq  %r13, %rax
    shrq  $2, %rax         # n/4
    testq %rax, %rax
    je    .Ltmp_scalar
    
.Ltmp_vec_loop:
    # load A[i*n + j .. j+3]
    movq  %r9, %rsi
    imulq %r13, %rsi       # i*n
    addq  %r11, %rsi
    leaq  (%r14,%rsi,8), %rsi
    vmovupd (%rsi), %ymm1
    
    # load x[j..j+3]
    leaq  (%r15,%r11,8), %rsi
    vmovupd (%rsi), %ymm2
    
    # ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    
    addq  $4, %r11
    decq  %rax
    jnz   .Ltmp_vec_loop
    
    # Horizontal add
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    # ymm0 has the sum in low double
    vmovsd %xmm0, (%r10)
    
    jmp   .Ltmp_done
    
.Ltmp_scalar:
    # scalar remainder (n < 4)
    vmovsd %xmm0, %xmm1
    testq %r13, %r13
    jle   .Ltmp_done
.Ltmp_scalar_loop:
    movq  %r9, %rsi
    imulq %r13, %rsi
    addq  %r11, %rsi
    leaq  (%r14,%rsi,8), %rsi
    movsd (%rsi), %xmm2
    leaq  (%r15,%r11,8), %rsi
    movsd (%rsi), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    incq  %r11
    cmpq  %r11, %r13
    jg    .Ltmp_scalar_loop
    movsd %xmm1, (%r10)
    
.Ltmp_done:
    
    # Now compute y[j] += A[i*n+j] * tmp[i] for j=0..n-1
    # Load tmp[i] once
    movsd (%r10), %xmm7    # tmp[i]
    vbroadcastsd %xmm7, %ymm7
    
    xorl  %r11d, %r11d    # j = 0
    testq %r13, %r13
    jle   .Ly_done
    
    # Vector loop over blocks of 4
    movq  %r13, %rax
    shrq  $2, %rax
    testq %rax, %rax
    je    .Ly_scalar
    
.Ly_vec_loop:
    # load A[i*n + j .. j+3]
    movq  %r9, %rsi
    imulq %r13, %rsi
    addq  %r11, %rsi
    leaq  (%r14,%rsi,8), %rsi
    vmovupd (%rsi), %ymm0
    
    # y[j] += A* tmp[i]
    leaq  (%rbx,%r11,8), %rsi
    vmovupd (%rsi), %ymm1
    vfmadd231pd %ymm7, %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)
    
    addq  $4, %r11
    decq  %rax
    jnz   .Ly_vec_loop
    
    jmp   .Ly_done
    
.Ly_scalar:
    # scalar remainder
.Ly_scalar_loop:
    movq  %r9, %rsi
    imulq %r13, %rsi
    addq  %r11, %rsi
    leaq  (%r14,%rsi,8), %rsi
    movsd (%rsi), %xmm0
    mulsd %xmm7, %xmm0
    leaq  (%rbx,%r11,8), %rsi
    movsd (%rsi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rsi)
    incq  %r11
    cmpq  %r11, %r13
    jg    .Ly_scalar_loop
    
.Ly_done:
    
    # Next i
    incq  %r9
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
