.text
.p2align 4
.globl atax
.type atax, @function
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    # Set all elements of y to zero.
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %r11
    andq    $-4, %r11              # n rounded down to a multiple of 4
    xorl    %eax, %eax             # j = 0

.Lzero_vector_test:
    cmpq    %r11, %rax
    jae     .Lzero_scalar_test
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vector_test

.Lzero_scalar_test:
    cmpq    %rsi, %rax
    jae     .Lzero_done
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero_scalar_test

.Lzero_done:
    testq   %rdi, %rdi
    jle     .Lreturn
    xorl    %r10d, %r10d           # i = 0

.Lrow_loop:
    # Compute tmp[i] = dot(A[i,*], x).
    movq    %rsi, %r11
    andq    $-4, %r11              # vectorized portion of n
    xorl    %eax, %eax             # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0    # four partial dot-product sums

.Ldot_vector_test:
    cmpq    %r11, %rax
    jae     .Ldot_reduce
    vmovupd (%rdx,%rax,8), %ymm1
    vmovupd (%rcx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Ldot_vector_test

.Ldot_reduce:
    # Reduce the four partial sums to the low scalar of xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar_test:
    cmpq    %rsi, %rax
    jae     .Ldot_done
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ldot_scalar_test

.Ldot_done:
    vmovsd  %xmm0, (%r9,%r10,8)
    vbroadcastsd (%r9,%r10,8), %ymm3

    # Compute y[j] += A[i,j] * tmp[i].
    xorl    %eax, %eax             # j = 0

.Ly_vector_test:
    cmpq    %r11, %rax
    jae     .Ly_scalar_test
    vmovupd (%rdx,%rax,8), %ymm1
    vmovupd (%r8,%rax,8), %ymm2
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Ly_vector_test

.Ly_scalar_test:
    cmpq    %rsi, %rax
    jae     .Lrow_done
    vmovsd  (%rdx,%rax,8), %xmm1
    vmovsd  (%r8,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Ly_scalar_test

.Lrow_done:
    incq    %r10
    leaq    (%rdx,%rsi,8), %rdx    # advance A by one row
    cmpq    %rdi, %r10
    jl      .Lrow_loop

.Lreturn:
    vzeroupper
    ret

.size atax, .-atax
.section .note.GNU-stack,"",@progbits
