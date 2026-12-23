    .text
    .globl  atax
    .type   atax, @function
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
atax:
    movq    %rsi, %r11
    andq    $-4, %r11              # r11 = n rounded down to multiple of 4

    # ---- y = 0 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    testq   %r11, %r11
    jz      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lzero_vec
.Lzero_tail:
    cmpq    %rsi, %rax
    jae     .Lzero_done
.Lzero_tail_loop:
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lzero_tail_loop
.Lzero_done:

    movq    %rdx, %r10             # r10 = current row pointer
    xorq    %rdx, %rdx             # rdx = i

.Lrow_loop:
    # ---- tmp[i] = sum_j A[i][j]*x[j] ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    testq   %r11, %r11
    jz      .Ldot_reduce
.Ldot_vec:
    vmovupd (%r10,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Ldot_vec
.Ldot_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    cmpq    %rsi, %rax
    jae     .Ldot_done
.Ldot_tail:
    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Ldot_tail
.Ldot_done:
    vmovsd  %xmm0, (%r9,%rdx,8)

    # ---- y[j] += A[i][j]*tmp[i] ----
    vbroadcastsd %xmm0, %ymm2
    xorq    %rax, %rax
    testq   %r11, %r11
    jz      .Lupd_tail_check
.Lupd_vec:
    vmovupd (%r10,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lupd_vec
.Lupd_tail_check:
    cmpq    %rsi, %rax
    jae     .Lupd_done
.Lupd_tail:
    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lupd_tail
.Lupd_done:

    leaq    (%r10,%rsi,8), %r10    # next row
    incq    %rdx
    cmpq    %rdi, %rdx
    jb      .Lrow_loop

    vzeroupper
    ret
    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
