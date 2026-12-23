    .text
    .globl atax
    .type atax, @function
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
atax:
    movq    %rsi, %r11
    andq    $-4, %r11              # r11 = n rounded down to multiple of 4

    # ---- y = 0 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lz4:
    cmpq    %r11, %rax
    jge     .Lz1
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lz4
.Lz1:
    cmpq    %rsi, %rax
    jge     .Lzdone
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lz1
.Lzdone:

    xorl    %r10d, %r10d           # i = 0
.Lrow:
    # ---- t = dot(A_i, x) ----
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax
.Ld4:
    cmpq    %r11, %rax
    jge     .Ldred
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .Ld4
.Ldred:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
.Ld1:
    cmpq    %rsi, %rax
    jge     .Lddone
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    jmp     .Ld1
.Lddone:
    vmovsd  %xmm1, (%r9,%r10,8)    # tmp[i] = t

    # ---- y += t * A_i ----
    vbroadcastsd %xmm1, %ymm3
    xorl    %eax, %eax
.La4:
    cmpq    %r11, %rax
    jge     .La1
    vmulpd  (%rdx,%rax,8), %ymm3, %ymm2
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .La4
.La1:
    cmpq    %rsi, %rax
    jge     .Ladone
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm2
    vaddsd  (%r8,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    incq    %rax
    jmp     .La1
.Ladone:
    leaq    (%rdx,%rsi,8), %rdx    # next row
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
