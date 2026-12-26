    .text
    .globl atax
    .type atax, @function
atax:
    # r11 = n rounded down to a multiple of 4
    movq    %rsi, %r11
    andq    $-4, %r11

    # Clear y[0..n-1].
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d

    cmpq    %r11, %r10
    jae     .Lclear_scalar_test
.Lclear_vector:
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    cmpq    %r11, %r10
    jb      .Lclear_vector

.Lclear_scalar_test:
    cmpq    %rsi, %r10
    jae     .Lclear_done
.Lclear_scalar:
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jb      .Lclear_scalar

.Lclear_done:
    testq   %rdi, %rdi
    jz      .Lreturn

.Lrow_loop:
    # Compute tmp[i] = dot(A[i,*], x), with four vector partial sums.
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %r10d, %r10d

    cmpq    %r11, %r10
    jae     .Ldot_reduce
.Ldot_vector:
    vmovupd (%rdx,%r10,8), %ymm2
    vmulpd  (%rcx,%r10,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %r10
    cmpq    %r11, %r10
    jb      .Ldot_vector

.Ldot_reduce:
    # Reduce the four double-precision lanes to one scalar in xmm1.
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    cmpq    %rsi, %r10
    jae     .Ldot_done
.Ldot_scalar:
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %r10
    cmpq    %rsi, %r10
    jb      .Ldot_scalar

.Ldot_done:
    vmovsd  %xmm1, (%r9)
    vbroadcastsd (%r9), %ymm3

    # Update y[j] += A[i][j] * tmp[i].
    xorl    %r10d, %r10d
    cmpq    %r11, %r10
    jae     .Lupdate_scalar_test
.Lupdate_vector:
    vmovupd (%rdx,%r10,8), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  (%r8,%r10,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    cmpq    %r11, %r10
    jb      .Lupdate_vector

.Lupdate_scalar_test:
    cmpq    %rsi, %r10
    jae     .Lrow_done
.Lupdate_scalar:
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  (%r8,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jb      .Lupdate_scalar

.Lrow_done:
    # Advance to the next row and the next tmp element.
    leaq    (%rdx,%rsi,8), %rdx
    addq    $8, %r9
    decq    %rdi
    jnz     .Lrow_loop

.Lreturn:
    vzeroupper
    ret
    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
