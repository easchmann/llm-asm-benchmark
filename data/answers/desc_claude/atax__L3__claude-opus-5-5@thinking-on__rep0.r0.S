    .text
    .globl  atax
    .type   atax, @function
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
atax:
    movq    %rsi, %r11
    andq    $-4, %r11               # r11 = n rounded down to a multiple of 4

    # ---- y = 0 ----
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
.Lz4:
    cmpq    %r11, %rax
    jae     .Lzt
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lz4
.Lzt:
    cmpq    %rsi, %rax
    jae     .Lzdone
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzt
.Lzdone:

    xorl    %r10d, %r10d            # i = 0
.Lrow:
    # ---- t = dot(A[i,:], x) ----
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax
.Ld4:
    cmpq    %r11, %rax
    jae     .Ldred
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .Ld4
.Ldred:
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
.Ldt:
    cmpq    %rsi, %rax
    jae     .Lddone
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    incq    %rax
    jmp     .Ldt
.Lddone:
    vmovsd  %xmm1, (%r9,%r10,8)     # tmp[i] = t

    # ---- y += t * A[i,:] ----
    vbroadcastsd %xmm1, %ymm1
    xorl    %eax, %eax
.La4:
    cmpq    %r11, %rax
    jae     .Lat
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm3
    vaddpd  (%r8,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .La4
.Lat:
    cmpq    %rsi, %rax
    jae     .Ladone
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm3
    vaddsd  (%r8,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rax,8)
    incq    %rax
    jmp     .Lat
.Ladone:
    leaq    (%rdx,%rsi,8), %rdx     # next row
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
    ret
    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
