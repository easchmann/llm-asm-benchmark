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
    movq  %r9,  %r10        # tmp (save in callee-saved)
    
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
    xorl  %r9d, %r9d        # i = 0
.Li_loop:
    cmpq  %r9, %r12
    jge   .Ldone_outer
    
    # tmp[i] = 0.0
    movsd %xmm0, (%r10,%r9,8)
    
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
    
    movq  %r9, %rsi
    imulq %r13, %rsi       # i*n
    leaq  (%r14,%rsi,8), %rsi  # &A[i][0]
    
    movq  %rsi, %rbp       # keep row pointer
    
.Ltmp_vec_loop:
    # load A[i*n + j .. j+3]
    vmovupd (%rsi,%r11,8), %ymm1
    
    # load x[j..j+3]
    vmovupd (%r15,%r11,8), %ymm2
    
    # ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    
    addq  $4, %r11
    decq  %rax
    jnz   .Ltmp_vec_loop
    
    # Horizontal add: sum the 4 doubles in ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vpshufd $0x4e, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovsd %xmm0, (%r10,%r9,8)  # store tmp[i]
    
    jmp   .Ltmp_scalar_done
    
.Ltmp_scalar:
    # scalar remainder (n < 4)
    movq  %r9, %rsi
    imulq %r13, %rsi
    leaq  (%r14,%rsi,8), %rsi
    xorl  %r11d, %r11d
    vxorpd %xmm1, %xmm1, %xmm1
.Ltmp_scalar_loop:
    movsd (%rsi,%r11,8), %xmm2
    movsd (%r15,%r11,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    incq  %r11
    cmpq  %r11, %r13
    jg    .Ltmp_scalar_loop
    movsd %xmm1, (%r10,%r9,8)
    
.Ltmp_scalar_done:
    # Continue to second loop over j
    
    # Now compute y[j] += A[i*n+j] * tmp[i] for j=0..n-1
    # Load tmp[i] once
    movsd (%r10,%r9,8), %xmm7    # tmp[i]
    vbroadcastsd %xmm7, %ymm7
    
    xorl  %r11d, %r11d    # j = 0
    testq %r13, %r13
    jle   .Ly_done
    
    # Vector loop over blocks of 4
    movq  %r13, %rax
    shrq  $2, %rax
    testq %rax, %rax
    je    .Ly_scalar
    
    movq  %r9, %rsi
    imulq %r13, %rsi
    leaq  (%r14,%rsi,8), %rsi  # &A[i][0]
    
.Ly_vec_loop:
    # load A[i*n + j .. j+3]
    vmovupd (%rsi,%r11,8), %ymm0
    
    # y[j] += A* tmp[i]
    vmovupd (%rbx,%r11,8), %ymm1
    vfmadd231pd %ymm7, %ymm0, %ymm1
    vmovupd %ymm1, (%rbx,%r11,8)
    
    addq  $4, %r11
    decq  %rax
    jnz   .Ly_vec_loop
    
    jmp   .Ly_done
    
.Ly_scalar:
    # scalar remainder
.Ly_scalar_loop:
    movq  %r9, %rsi
    imulq %r13, %rsi
    leaq  (%r14,%rsi,8), %rsi
    movsd (%rsi,%r11,8), %xmm0
    mulsd %xmm7, %xmm0
    movsd (%rbx,%r11,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rbx,%r11,8)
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
