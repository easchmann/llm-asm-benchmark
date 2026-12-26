.globl atax
.text

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    # No saving needed; all registers are caller-saved.

    # Clear y
    movq    %rsi, %r11
    andq    $-4, %r11           # r11 = n & ~3
    xorq    %r10, %r10
.Lclear_y_vec:
    cmpq    %r11, %r10
    jae     .Lclear_y_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lclear_y_vec
.Lclear_y_scalar:
    cmpq    %rsi, %r10
    jae     .Lrow_loop
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .Lclear_y_scalar

.Lrow_loop:
    # rdx points to current row A[i]; inner loops use offsets from rdx
    xorq    %r10, %r10
    vxorpd  %ymm0, %ymm0, %ymm0   # zero accumulator for dot product
    # vector dot product loop
    cmpq    %r11, %r10
    jae     .Ldot_scalar
.Ldot_vec:
    vmovupd (%rdx,%r10,8), %ymm1
    vmovupd (%rcx,%r10,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %r10
    cmpq    %r11, %r10
    jb      .Ldot_vec

    # horizontal add of 4 lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovshdup %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar:
    cmpq    %rsi, %r10
    jae     .Lstore_tmp
    vmovsd  (%rdx,%r10,8), %xmm1
    vmovsd  (%rcx,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Ldot_scalar

.Lstore_tmp:
    vmovsd  %xmm0, (%r9)        # tmp[i] = s

    # Broadcast s and update y[i][j] += A[i][j] * s
    vbroadcastsd %xmm0, %ymm0

    xorq    %r10, %r10
    cmpq    %r11, %r10
    jae     .Lupdate_scalar
.Lupdate_vec:
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r8,%r10,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    addq    $4, %r10
    cmpq    %r11, %r10
    jb      .Lupdate_vec

.Lupdate_scalar:
    cmpq    %rsi, %r10
    jae     .Lnext_row
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r8,%r10,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)
    incq    %r10
    jmp     .Lupdate_scalar

.Lnext_row:
    # advance row pointer, tmp pointer, decrement m counter
    imulq   $8, %rsi, %rax
    addq    %rax, %rdx
    addq    $8, %r9
    decq    %rdi
    jnz     .Lrow_loop

    vzeroupper
    ret
