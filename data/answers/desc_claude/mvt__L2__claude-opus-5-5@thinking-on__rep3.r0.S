    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    xorq    %r10, %r10              # i = 0
    movq    %rdi, %r11
    andq    $-4, %r11               # n4 = n & ~3

.Lrow:
    vbroadcastsd (%r8,%r10,8), %ymm1    # y_2[i] broadcast
    vxorpd  %ymm0, %ymm0, %ymm0         # acc = 0
    xorq    %rax, %rax                  # j = 0
    testq   %r11, %r11
    jz      .Lreduce

.Lvec:
    vmovupd (%r9,%rax,8), %ymm2         # A[i, j..j+3]
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm3 # * y_1[j..]
    vaddpd  %ymm3, %ymm0, %ymm0         # acc += 
    vmulpd  %ymm1, %ymm2, %ymm4         # A * y_2[i]
    vaddpd  (%rdx,%rax,8), %ymm4, %ymm4 # + x2[j..]
    vmovupd %ymm4, (%rdx,%rax,8)        # store x2[j..]
    addq    $4, %rax
    cmpq    %r11, %rax
    jb      .Lvec

.Lreduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0         # xmm0 = scalar sum

    cmpq    %rdi, %rax
    jae     .Ldone

.Lscalar:
    vmovsd  (%r9,%rax,8), %xmm2         # A[i,j]
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  (%rdx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar

.Ldone:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)        # x1[i] += dot
    leaq    (%r9,%rdi,8), %r9           # next row of A
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
