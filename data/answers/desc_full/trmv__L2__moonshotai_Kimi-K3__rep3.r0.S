    .text
    .globl  trmv
    .type   trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L (row-major, lower triangle valid), rdx = x, rcx = y
#   y[i] = sum_{j=0..i} L[i*n+j] * x[j]
trmv:
    test    %rdi, %rdi
    jle     .Ldone
    xor     %r8d, %r8d                # i = 0

.Lrow:
    mov     %r8, %r10
    imul    %rdi, %r10                # r10 = i*n
    lea     (%rsi,%r10,8), %r10       # r10 = &L[i*n]  (row base)
    lea     1(%r8), %r11              # r11 = m = i+1 (length of row to use)

    vxorpd  %ymm0, %ymm0, %ymm0       # 4 vector accumulators
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm8, %xmm8, %xmm8       # scalar accumulator
    xor     %r9d, %r9d                # j = 0

    # ---- process 16 elements per iteration ----
    mov     %r11, %rax
    shr     $4, %rax                  # number of full 16-blocks
    je      .Lchk4
.Lloop16:
    vmovupd   (%r10,%r9,8), %ymm4
    vmulpd    (%rdx,%r9,8), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd 32(%r10,%r9,8), %ymm5
    vmulpd  32(%rdx,%r9,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%r10,%r9,8), %ymm6
    vmulpd  64(%rdx,%r9,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd 96(%r10,%r9,8), %ymm7
    vmulpd  96(%rdx,%r9,8), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    add     $16, %r9
    dec     %rax
    jne     .Lloop16

    # ---- process 4 elements per iteration (0..3 blocks) ----
.Lchk4:
    mov     %r11, %rax
    sub     %r9, %rax                 # remaining = m - j  (0..15)
    shr     $2, %rax                  # full 4-blocks (0..3)
    je      .Ltail
.Lloop4:
    vmovupd (%r10,%r9,8), %ymm4
    vmulpd  (%rdx,%r9,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $4, %r9
    dec     %rax
    jne     .Lloop4

    # ---- scalar remainder (0..3 elements) ----
.Ltail:
    mov     %r11, %rax
    sub     %r9, %rax                 # remaining (0..3)
    je      .Lreduce
.Ltail1:
    vmovsd  (%r10,%r9,8), %xmm4
    vmulsd  (%rdx,%r9,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm8, %xmm8
    inc     %r9
    dec     %rax
    jne     .Ltail1

    # ---- horizontal reduction ----
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # low = s0+s2, high = s1+s3
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       # low = total of 4 lanes
    vaddsd  %xmm8, %xmm0, %xmm0       # plus scalar remainder
    vmovsd  %xmm0, (%rcx,%r8,8)       # y[i]

    inc     %r8
    cmp     %rdi, %r8
    jb      .Lrow

    vzeroupper
.Ldone:
    ret
    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
