    .text
    .globl  atax
    .type   atax, @function
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
atax:
    movq    %rsi, %r11
    andq    $-4, %r11               # r11 = n rounded down to a multiple of 4
    leaq    (,%rsi,8), %r10         # r10 = row stride in bytes

    # ---- y = 0 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
    testq   %r11, %r11
    jz      .Lz_tail
.Lz4:
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lz4
.Lz_tail:
    cmpq    %rsi, %rax
    jae     .Lrow
.Lz1:
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lz1

    # ---- for each row ----
.Lrow:
    # t = dot(A[i,:], x)
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax
    testq   %r11, %r11
    jz      .Ld_red
.Ld4:
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Ld4
.Ld_red:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    cmpq    %rsi, %rax
    jae     .Ld_done
.Ld1:
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Ld1
.Ld_done:
    vmovsd  %xmm1, (%r9)            # tmp[i] = t
    vbroadcastsd %xmm1, %ymm3

    # y += t * A[i,:]
    xorl    %eax, %eax
    testq   %r11, %r11
    jz      .La_tail
.La4:
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .La4
.La_tail:
    cmpq    %rsi, %rax
    jae     .La_done
.La1:
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r8,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .La1
.La_done:
    addq    %r10, %rdx              # next row
    addq    $8, %r9                 # next tmp element
    decq    %rdi
    jnz     .Lrow

    vzeroupper
    ret
    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
