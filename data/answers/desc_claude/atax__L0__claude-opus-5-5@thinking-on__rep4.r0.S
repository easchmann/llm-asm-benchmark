    .text
    .globl atax
    .type atax, @function
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
atax:
    pushq   %rbx

    # ---- y[j] = 0 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
    movq    %rsi, %rbx
    andq    $-4, %rbx
.Lz4:
    cmpq    %rbx, %rax
    jge     .Lzt
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lz4
.Lzt:
    cmpq    %rsi, %rax
    jge     .Lzd
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzt
.Lzd:

    movq    %rdx, %r10          # row pointer
    xorl    %r11d, %r11d        # i = 0

.Lrow:
    # ---- tmp[i] = dot(A_row, x) ----
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax
    movq    %rsi, %rbx
    andq    $-8, %rbx
.Ld8:
    cmpq    %rbx, %rax
    jge     .Ld4
    vmovupd (%r10,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%r10,%rax,8), %ymm3
    vmulpd  32(%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rax
    jmp     .Ld8
.Ld4:
    movq    %rsi, %rbx
    andq    $-4, %rbx
    cmpq    %rbx, %rax
    jge     .Ldred
    vmovupd (%r10,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
.Ldred:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Ldt:
    cmpq    %rsi, %rax
    jge     .Ldd
    vmovsd  (%r10,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .Ldt
.Ldd:
    vmovsd  %xmm0, (%r9,%r11,8)

    # ---- y[j] += A_row[j] * tmp[i] ----
    vbroadcastsd %xmm0, %ymm4
    xorl    %eax, %eax
    movq    %rsi, %rbx
    andq    $-4, %rbx
.Ly4:
    cmpq    %rbx, %rax
    jge     .Lyt
    vmovupd (%r10,%rax,8), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Ly4
.Lyt:
    cmpq    %rsi, %rax
    jge     .Lyd
    vmovsd  (%r10,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r8,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    incq    %rax
    jmp     .Lyt
.Lyd:
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
