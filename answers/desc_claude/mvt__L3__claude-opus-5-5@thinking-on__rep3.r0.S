    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    movq    %rdi, %r11
    andq    $-4, %r11              # r11 = n rounded down to multiple of 4
    xorl    %r10d, %r10d           # i = 0

.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0    # dot accumulator for x1[i]
    vbroadcastsd (%r8,%r10,8), %ymm1   # y_2[i] broadcast
    xorl    %eax, %eax             # j = 0
    testq   %r11, %r11
    jz      .Lreduce

.Lvec:
    vmovupd (%r9,%rax,8), %ymm2            # A[i][j..j+3]
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm3    # * y_1[j..]
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm2, %ymm2            # * y_2[i]
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)           # x2[j..] += ...
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lvec

.Lreduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    cmpq    %rdi, %rax
    jae     .Lrowdone

.Lscalar:
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar

.Lrowdone:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)   # x1[i] += dot
    leaq    (%r9,%rdi,8), %r9      # next row of A
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
