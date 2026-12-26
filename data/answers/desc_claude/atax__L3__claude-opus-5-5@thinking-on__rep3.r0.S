    .text
    .globl  atax
    .type   atax, @function
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
atax:
    movq    %rsi, %r10
    andq    $-4, %r10               # r10 = n rounded down to multiple of 4

    # ---- zero y ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lz:
    cmpq    %r10, %rax
    jge     .Lzt
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lz
.Lzt:
    cmpq    %rsi, %rax
    jge     .Lzd
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzt
.Lzd:
    xorl    %r11d, %r11d            # i = 0

.Lrow:
    # ---- t = dot(A_i, x) ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Ld:
    cmpq    %r10, %rax
    jge     .Ldh
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Ld
.Ldh:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ldt:
    cmpq    %rsi, %rax
    jge     .Ldd
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .Ldt
.Ldd:
    vmovsd  %xmm0, (%r9,%r11,8)     # tmp[i] = t
    vbroadcastsd %xmm0, %ymm3

    # ---- y += t * A_i ----
    xorl    %eax, %eax
.Lu:
    cmpq    %r10, %rax
    jge     .Lut
    vmulpd  (%rdx,%rax,8), %ymm3, %ymm2
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lu
.Lut:
    cmpq    %rsi, %rax
    jge     .Lud
    vmulsd  (%rdx,%rax,8), %xmm3, %xmm2
    vaddsd  (%r8,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    incq    %rax
    jmp     .Lut
.Lud:
    leaq    (%rdx,%rsi,8), %rdx     # next row
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    vzeroupper
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
