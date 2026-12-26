    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n rounded down to multiple of 4
    xorq    %r10, %r10             # i = 0

.Lrow:
    vbroadcastsd (%r8,%r10,8), %ymm0   # ymm0 = y_2[i] broadcast
    vxorpd  %ymm1, %ymm1, %ymm1        # accumulator for row dot product
    xorq    %r11, %r11                 # j = 0
    testq   %rax, %rax
    jz      .Lreduce

.Lvec:
    vmovupd (%r9,%r11,8), %ymm2        # A[i, j..j+3]
    vmulpd  (%rcx,%r11,8), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1        # acc += A*y_1
    vmulpd  %ymm0, %ymm2, %ymm4        # A * y_2[i]
    vaddpd  (%rdx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)       # x2[j..j+3] += ...
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lvec

.Lreduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1        # xmm1 = horizontal sum

    cmpq    %rdi, %r11
    jae     .Ldone

.Lscalar:
    vmovsd  (%r9,%r11,8), %xmm2        # A[i,j]
    vmulsd  (%rcx,%r11,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1        # sum += A[i,j]*y_1[j]
    vmulsd  %xmm0, %xmm2, %xmm4        # A[i,j]*y_2[i]
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)       # x2[j] += ...
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lscalar

.Ldone:
    vaddsd  (%rsi,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r10,8)       # x1[i] += sum
    leaq    (%r9,%rdi,8), %r9          # A += n (next row)
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
