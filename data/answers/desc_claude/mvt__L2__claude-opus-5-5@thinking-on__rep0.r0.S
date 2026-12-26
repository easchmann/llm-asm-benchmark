    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    xorq    %r10, %r10              # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax               # n4 = n & ~3
.Lrow:
    vbroadcastsd (%r8,%r10,8), %ymm1    # y_2[i] broadcast
    vxorpd  %ymm0, %ymm0, %ymm0         # dot accumulator
    xorq    %r11, %r11                  # j = 0
    cmpq    %rax, %r11
    jge     .Lreduce
.Lvec:
    vmovupd (%r9,%r11,8), %ymm2         # A[i][j..j+3]
    vmulpd  (%rcx,%r11,8), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0         # acc += A*y_1
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  (%rdx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)        # x2[j] += A[i][j]*y_2[i]
    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .Lvec
.Lreduce:
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    cmpq    %rdi, %r11
    jge     .Lrowdone
.Lscalar:
    vmovsd  (%r9,%r11,8), %xmm2
    vmulsd  (%rcx,%r11,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lscalar
.Lrowdone:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)        # x1[i] += dot
    leaq    (%r9,%rdi,8), %r9           # next row of A
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow
    vzeroupper
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
