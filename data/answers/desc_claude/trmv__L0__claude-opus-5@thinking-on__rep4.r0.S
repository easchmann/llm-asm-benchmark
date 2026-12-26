    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# for i in [0,n):  y[i] = sum_{j<=i} L[i*n+j] * x[j]

trmv:
    test    %rdi, %rdi
    jle     .Ldone

    mov     %rsi, %r9               # r9 = row pointer (&L[i*n])
    mov     %rdi, %rsi
    shl     $3, %rsi                # rsi = n*8 (row stride in bytes)
    xor     %r8d, %r8d              # i = 0

    .p2align 4
.Lrow:
    lea     1(%r8), %r10            # len = i+1

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    xor     %r11d, %r11d            # j = 0

    mov     %r10, %rax
    shr     $4, %rax                # number of 16-element blocks
    jz      .Lafter16

    .p2align 4
.Lloop16:
    vmovupd   (%r9,%r11,8), %ymm4
    vmulpd    (%rdx,%r11,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd 32(%r9,%r11,8), %ymm5
    vmulpd  32(%rdx,%r11,8), %ymm5, %ymm5
    vaddpd    %ymm5, %ymm1, %ymm1

    vmovupd 64(%r9,%r11,8), %ymm6
    vmulpd  64(%rdx,%r11,8), %ymm6, %ymm6
    vaddpd    %ymm6, %ymm2, %ymm2

    vmovupd 96(%r9,%r11,8), %ymm7
    vmulpd  96(%rdx,%r11,8), %ymm7, %ymm7
    vaddpd    %ymm7, %ymm3, %ymm3

    add     $16, %r11
    dec     %rax
    jnz     .Lloop16

.Lafter16:
    mov     %r10, %rax
    sub     %r11, %rax              # remaining elements
    shr     $2, %rax                # number of 4-element blocks
    jz      .Lafter4

    .p2align 4
.Lloop4:
    vmovupd (%r9,%r11,8), %ymm4
    vmulpd  (%rdx,%r11,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $4, %r11
    dec     %rax
    jnz     .Lloop4

.Lafter4:
    # horizontal reduction of ymm0..ymm3 into xmm0 (scalar)
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # scalar tail (at most 3 elements)
    cmp     %r10, %r11
    jge     .Lstore

    .p2align 4
.Ltail:
    vmovsd  (%r9,%r11,8), %xmm4
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    inc     %r11
    cmp     %r10, %r11
    jl      .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    add     %rsi, %r9               # next row
    inc     %r8
    cmp     %rdi, %r8
    jl      .Lrow

.Ldone:
    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
