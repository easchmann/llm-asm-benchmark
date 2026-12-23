    .text
    .globl atax
    .type atax, @function
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    # r11 = n & -4  (largest multiple of 4 <= n)
    movq    %rsi, %r11
    andq    $-4, %r11

    # Clear y (size n)
    xorl    %r10d, %r10d
.Lclear_y_vec:
    cmpq    %r11, %r10
    jae     .Lclear_y_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_y_vec
.Lclear_y_scalar:
    cmpq    %rsi, %r10
    jae     .Lclear_y_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclear_y_scalar
.Lclear_y_done:

    # Main loop over rows (i from 0 to m-1)
    # rdi = m (rows remaining)
    # rdx = pointer to A row
    # r9 = pointer to tmp[i]
.Lrow_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    # Dot product: sum_{j} A[i][j] * x[j]
    vxorpd  %ymm0, %ymm0, %ymm0   # partial sums
    xorl    %r10d, %r10d
.Ldot_vec:
    cmpq    %r11, %r10
    jae     .Ldot_reduce
    vmovupd (%rdx,%r10,8), %ymm1
    vmovupd (%rcx,%r10,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot_vec
.Ldot_reduce:
    # horizontal add: sum the 4 lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    # scalar tail for dot product
    cmpq    %rsi, %r10
    jae     .Ldot_done
.Ldot_scalar:
    vmovsd  (%rdx,%r10,8), %xmm1
    vmovsd  (%rcx,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    cmpq    %rsi, %r10
    jb      .Ldot_scalar
.Ldot_done:
    # store scalar result to tmp[i]
    vmovsd  %xmm0, (%r9)

    # update y[j] += A[i][j] * s for all j
    vbroadcastsd (%r9), %ymm0   # broadcast s
    xorl    %r10d, %r10d
.Lupdate_vec:
    cmpq    %r11, %r10
    jae     .Lupdate_scalar
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r8,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupdate_vec
.Lupdate_scalar:
    cmpq    %rsi, %r10
    jae     .Lupdate_done
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r8,%r10,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)
    incq    %r10
    jmp     .Lupdate_scalar
.Lupdate_done:

    # advance pointers
    imulq   $8, %rsi, %rax
    addq    %rax, %rdx
    addq    $8, %r9
    decq    %rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size atax, .-atax
