    .text
    .globl  atax
    .type   atax, @function
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
atax:
    # ---- y = 0 ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
    movq    %rsi, %r11
    andq    $-4, %r11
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
    movq    %rdx, %r10          # r10 = current row pointer
    movq    %rsi, %r11
    andq    $-8, %r11           # r11 = n & ~7
    movq    %rsi, %rdx
    andq    $-4, %rdx           # rdx = n & ~3

.Lrow:
    # ---- t = dot(A_i, x) ----
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax
.Ld8:
    cmpq    %r11, %rax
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
    cmpq    %rdx, %rax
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
.Ld1:
    cmpq    %rsi, %rax
    jge     .Lddone
    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ld1
.Lddone:
    vmovsd  %xmm0, (%r9)
    vbroadcastsd %xmm0, %ymm4

    # ---- y += t * A_i ----
    xorl    %eax, %eax
.Ly8:
    cmpq    %r11, %rax
    jge     .Ly4
    vmulpd  (%r10,%rax,8), %ymm4, %ymm2
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    vmulpd  32(%r10,%rax,8), %ymm4, %ymm3
    vaddpd  32(%r8,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, 32(%r8,%rax,8)
    addq    $8, %rax
    jmp     .Ly8
.Ly4:
    cmpq    %rdx, %rax
    jge     .Ly1
    vmulpd  (%r10,%rax,8), %ymm4, %ymm2
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    addq    $4, %rax
.Ly1:
    cmpq    %rsi, %rax
    jge     .Lydone
    vmulsd  (%r10,%rax,8), %xmm4, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Ly1
.Lydone:
    addq    $8, %r9
    leaq    (%r10,%rsi,8), %r10
    decq    %rdi
    jnz     .Lrow

    vzeroupper
    ret
    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
