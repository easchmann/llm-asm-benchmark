    .text
    .globl atax
    .type atax, @function
atax:
    # m in %rdi, n in %rsi, A in %rdx, x in %rcx, y in %r8, tmp in %r9

    # r11 = n & -4   (number of columns for vector part)
    movq    %rsi, %r11
    andq    $-4, %r11

    # -------- Clear y (since y is output only and undefined initially) --------
    xorl    %eax, %eax            # j = 0
.Lclear_vec:
    cmpq    %r11, %rax
    jge     .Lclear_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lclear_vec
.Lclear_scalar:
    cmpq    %rsi, %rax
    jge     .Lclear_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lclear_scalar
.Lclear_done:

    # Save n*8 in %rsi? We still need n for later, so keep it.
    # We will use %rsi as n for loop bounds later.

    # -------- Main loop over rows i = 0 .. m-1 ----------
    # rdi = remaining rows = m
    # rdx = A pointer to current row
    # r9  = tmp pointer
.Lrow_loop:
    testq   %rdi, %rdi
    jle     .Ldone

    # -------- Dot product: sum A[i][j]*x[j] for j=0..n-1 ----------
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator = 0 (4 lanes)
    xorl    %eax, %eax             # j = 0
    cmpq    %r11, %rax
    jge     .Ldot_scalar
.Ldot_vec:
    # load A[i][j] and x[j] (4 doubles)
    vmovupd (%rdx,%rax,8), %ymm1
    vmovupd (%rcx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Ldot_vec

    # horizontal add: combine 4 lanes into one scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # now xmm0[0] = sum

    # scalar tail
.Ldot_scalar:
    vxorpd  %xmm1, %xmm1, %xmm1    # s = 0
    cmpq    %rsi, %rax
    jge     .Ldot_end
.Ldot_tail:
    vmovsd  (%rdx,%rax,8), %xmm2
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Ldot_tail
.Ldot_end:
    # combine: scalar tail result in xmm1[0], vector result in xmm0[0]
    vaddsd  %xmm1, %xmm0, %xmm0    # s = total
    vmovsd  %xmm0, (%r9)           # store tmp[i]

    # -------- Update y[j] += A[i][j] * s for j=0..n-1 ----------
    # broadcast s to all lanes
    vbroadcastsd (%r9), %ymm0
    xorl    %eax, %eax
    cmpq    %r11, %rax
    jge     .Lupdate_scalar
.Lupdate_vec:
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r8,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jl      .Lupdate_vec
.Lupdate_scalar:
    cmpq    %rsi, %rax
    jge     .Lupdate_end
.Lupdate_tail:
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r8,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lupdate_tail
.Lupdate_end:

    # advance pointers
    imulq   $8, %rsi, %rax
    addq    %rax, %rdx             # A += 8*n
    addq    $8, %r9                # tmp++
    decq    %rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size atax, .-atax
