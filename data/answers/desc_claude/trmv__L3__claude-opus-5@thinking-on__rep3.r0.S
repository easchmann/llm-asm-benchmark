    .text
    .globl trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#
#   y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
#
trmv:
    test    %rdi, %rdi
    jle     .Ldone

    xor     %r8, %r8                # i = 0
    mov     %rsi, %r9               # row pointer = &L[0][0]

.Lrow:
    lea     1(%r8), %r10            # len = i + 1  (elements j = 0 .. i)
    xor     %r11, %r11              # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    mov     %r10, %rax
    and     $-8, %rax               # len8 = len & ~7
    je      .Ltail4

.Lloop8:
    vmovupd (%r9,%r11,8), %ymm2
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%r9,%r11,8), %ymm3
    vmulpd  32(%rdx,%r11,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $8, %r11
    cmp     %rax, %r11
    jb      .Lloop8

.Ltail4:
    vaddpd  %ymm1, %ymm0, %ymm0

    mov     %r10, %rax
    sub     %r11, %rax              # remaining elements
    cmp     $4, %rax
    jb      .Lhsum
    vmovupd (%r9,%r11,8), %ymm2
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %r11

.Lhsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmp     %r10, %r11
    jae     .Lstore

.Lscalar:
    vmovsd  (%r9,%r11,8), %xmm2
    vmulsd  (%rdx,%r11,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %r11
    cmp     %r10, %r11
    jb      .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    lea     (%r9,%rdi,8), %r9       # advance to next row
    inc     %r8
    cmp     %rdi, %r8
    jb      .Lrow

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
