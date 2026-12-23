    .text
    .globl atax
    .type atax, @function
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
atax:
    movq    %rsi, %r11
    andq    $-4, %r11               # r11 = n rounded down to multiple of 4

    # ---- y = 0 ----
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
    testq   %r11, %r11
    jz      .Lz_tail
.Lz_vec:
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lz_vec
.Lz_tail:
    cmpq    %rsi, %rax
    jae     .Lz_done
.Lz_s:
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lz_s
.Lz_done:

    movq    %rdx, %r10              # r10 = current row pointer
    leaq    (,%rsi,8), %rdx         # rdx = row stride in bytes

.Lrow:
    # ---- tmp[i] = dot(A[i], x) ----
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
    testq   %r11, %r11
    jz      .Ld_red
.Ld_vec:
    vmovupd (%r10,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Ld_vec
.Ld_red:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    cmpq    %rsi, %rax
    jae     .Ld_done
.Ld_s:
    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Ld_s
.Ld_done:
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9

    # ---- y += A[i] * tmp[i] ----
    vbroadcastsd %xmm0, %ymm2
    xorl    %eax, %eax
    testq   %r11, %r11
    jz      .Lu_tail
.Lu_vec:
    vmovupd (%r10,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lu_vec
.Lu_tail:
    cmpq    %rsi, %rax
    jae     .Lu_done
.Lu_s:
    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lu_s
.Lu_done:
    addq    %rdx, %r10
    decq    %rdi
    jnz     .Lrow

    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
