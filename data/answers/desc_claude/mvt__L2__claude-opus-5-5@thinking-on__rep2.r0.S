    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r11
    andq    $-4, %r11               # r11 = n & ~3
    xorl    %r10d, %r10d            # i = 0

.Lrow:
    vbroadcastsd (%r8,%r10,8), %ymm0    # y_2[i]
    vxorpd  %ymm1, %ymm1, %ymm1         # dot accumulator
    xorl    %eax, %eax                  # j = 0
    testq   %r11, %r11
    jz      .Lreduce

.Lvec:
    vmovupd (%r9,%rax,8), %ymm2         # A[i][j..j+3]
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm3 # * y_1[j..]
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm4         # A[i][j..] * y_2[i]
    vaddpd  (%rdx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rax,8)        # x2[j..] += ...
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lvec

.Lreduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1         # low lane = sum

    cmpq    %rdi, %rax
    jae     .Lend

.Lscalar:
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm2, %xmm4
    vaddsd  (%rdx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar

.Lend:
    vaddsd  (%rsi,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r10,8)        # x1[i] += dot
    leaq    (%r9,%rdi,8), %r9           # next row of A
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
.Ldone:
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
