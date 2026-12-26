    .text
    .globl atax
    .type atax, @function
atax:
    # r11 = n rounded down to a multiple of 4.
    movq    %rsi, %r11
    andq    $-4, %r11

    # Clear y, whose initial contents are undefined.
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d
.Lclear_vector:
    cmpq    %r11, %r10
    jae     .Lclear_scalar
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_vector

.Lclear_scalar:
    cmpq    %rsi, %r10
    jae     .Lrow_loop
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclear_scalar

    # Each iteration handles one row:
    #   s = dot(A[i,:], x)
    #   tmp[i] = s
    #   y += A[i,:] * s
.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r10d, %r10d

.Ldot_vector:
    cmpq    %r11, %r10
    jae     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm1
    vmovupd (%rcx,%r10,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_vector

.Ldot_reduce:
    # Add the upper two lanes to the lower two, then reduce to one scalar.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar:
    cmpq    %rsi, %r10
    jae     .Ldot_store
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Ldot_scalar

.Ldot_store:
    vmovsd  %xmm0, (%r9)
    vbroadcastsd (%r9), %ymm2
    xorl    %r10d, %r10d

.Lupdate_vector:
    cmpq    %r11, %r10
    jae     .Lupdate_scalar
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vmovupd (%r8,%r10,8), %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupdate_vector

.Lupdate_scalar:
    cmpq    %rsi, %r10
    jae     .Lnext_row
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r10,8)
    incq    %r10
    jmp     .Lupdate_scalar

.Lnext_row:
    leaq    (%rdx,%rsi,8), %rdx
    addq    $8, %r9
    decq    %rdi
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
