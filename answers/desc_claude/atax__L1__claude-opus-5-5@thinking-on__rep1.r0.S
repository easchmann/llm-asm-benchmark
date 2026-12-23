    .text
    .globl atax
    .type atax, @function
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
atax:
    movq    %rsi, %r10
    andq    $-4, %r10               # r10 = n rounded down to multiple of 4

    # ---- y = 0 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Lz4:
    cmpq    %r10, %rax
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

    xorl    %r11d, %r11d            # i = 0
.Lrow:
    # ---- tmp[i] = dot(A[i,:], x) ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
.Ld4:
    cmpq    %r10, %rax
    jge     .Ldred
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Ld4
.Ldred:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ld1:
    cmpq    %rsi, %rax
    jge     .Lddone
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ld1
.Lddone:
    vmovsd  %xmm0, (%r9,%r11,8)
    vbroadcastsd %xmm0, %ymm3

    # ---- y += A[i,:] * tmp[i] ----
    xorl    %eax, %eax
.Lu4:
    cmpq    %r10, %rax
    jge     .Lu1
    vmovupd (%rdx,%rax,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lu4
.Lu1:
    cmpq    %rsi, %rax
    jge     .Ludone
    vmovsd  (%rdx,%rax,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lu1
.Ludone:
    leaq    (%rdx,%rsi,8), %rdx     # next row
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
