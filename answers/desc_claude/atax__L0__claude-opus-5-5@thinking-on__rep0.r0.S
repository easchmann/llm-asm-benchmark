# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    .text
    .globl  atax
    .type   atax, @function
atax:
    movq    %rsi, %r10
    andq    $-4, %r10               # r10 = n rounded down to multiple of 4

    # ---- y[j] = 0 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r11, %r11
    cmpq    %r10, %r11
    jae     .Lzy_tail
.Lzy_vec:
    vmovupd %ymm0, (%r8,%r11,8)
    addq    $4, %r11
    cmpq    %r10, %r11
    jb      .Lzy_vec
.Lzy_tail:
    cmpq    %rsi, %r11
    jae     .Lzy_done
    vmovsd  %xmm0, (%r8,%r11,8)
    incq    %r11
    jmp     .Lzy_tail
.Lzy_done:

    xorq    %rax, %rax              # i = 0
.Lrow:
    # ---- tmp[i] = dot(A[i,:], x) ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r11, %r11
    cmpq    %r10, %r11
    jae     .Ldot_reduce
.Ldot_vec:
    vmovupd (%rdx,%r11,8), %ymm1
    vmulpd  (%rcx,%r11,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    cmpq    %r10, %r11
    jb      .Ldot_vec
.Ldot_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ldot_tail:
    cmpq    %rsi, %r11
    jae     .Ldot_done
    vmovsd  (%rdx,%r11,8), %xmm1
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .Ldot_tail
.Ldot_done:
    vmovsd  %xmm0, (%r9,%rax,8)

    # ---- y[j] += A[i,j] * tmp[i] ----
    vbroadcastsd %xmm0, %ymm2
    xorq    %r11, %r11
    cmpq    %r10, %r11
    jae     .Lupd_tail
.Lupd_vec:
    vmovupd (%rdx,%r11,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r8,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r11,8)
    addq    $4, %r11
    cmpq    %r10, %r11
    jb      .Lupd_vec
.Lupd_tail:
    cmpq    %rsi, %r11
    jae     .Lupd_done
    vmovsd  (%rdx,%r11,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r8,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r11,8)
    incq    %r11
    jmp     .Lupd_tail
.Lupd_done:

    leaq    (%rdx,%rsi,8), %rdx     # next row
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lrow

    vzeroupper
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
