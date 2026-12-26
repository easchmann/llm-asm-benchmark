# void trmv(long n, const double *L, const double *x, double *y)
# Lower-triangular matrix-vector product: y[i] = sum_{j<=i} L[i*n+j] * x[j]
# System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        xorq    %r8, %r8                # i = 0
        movq    %rsi, %r9               # r9 = &L[i*n]
.Lrow:
        leaq    1(%r8), %r10            # m = i + 1 (row length)
        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator 0
        vxorpd  %ymm1, %ymm1, %ymm1     # accumulator 1
        xorq    %r11, %r11              # j = 0

        movq    %r10, %rax
        andq    $-8, %rax               # m rounded down to a multiple of 8
.Lloop8:
        cmpq    %rax, %r11
        jae     .Lloop4
        vmovupd (%r9,%r11,8), %ymm2
        vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r9,%r11,8), %ymm3
        vmulpd  32(%rdx,%r11,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %r11
        jmp     .Lloop8

.Lloop4:
        movq    %r10, %rax
        andq    $-4, %rax               # m rounded down to a multiple of 4
        cmpq    %rax, %r11
        jae     .Lreduce
        vmovupd (%r9,%r11,8), %ymm2
        vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %r11

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = horizontal sum

.Ltail:
        cmpq    %r10, %r11
        jae     .Lstore
        vmovsd  (%r9,%r11,8), %xmm2
        vmulsd  (%rdx,%r11,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %r11
        jmp     .Ltail

.Lstore:
        vmovsd  %xmm0, (%rcx,%r8,8)     # y[i] = sum
        leaq    (%r9,%rdi,8), %r9       # next row
        incq    %r8
        cmpq    %rdi, %r8
        jb      .Lrow

        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
