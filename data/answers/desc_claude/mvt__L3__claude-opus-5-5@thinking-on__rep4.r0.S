# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# x1[i] += sum_j A[i][j] * y_1[j]
# x2[j] += sum_i A[i][j] * y_2[i]

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    pushq   %rbx
    movq    %rdi, %rbx
    andq    $-4, %rbx               # rbx = n rounded down to multiple of 4
    xorq    %r10, %r10              # i = 0
    movq    %r9, %rax               # rax = &A[i*n]

.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0     # row accumulator
    vbroadcastsd (%r8,%r10,8), %ymm1 # y_2[i] broadcast
    xorq    %r11, %r11              # j = 0
    cmpq    %rbx, %r11
    jae     .Lreduce

.Lvec:
    vmovupd (%rax,%r11,8), %ymm2            # A[i][j..j+3]
    vmulpd  (%rcx,%r11,8), %ymm2, %ymm3     # * y_1[j..j+3]
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm2, %ymm4             # * y_2[i]
    vaddpd  (%rdx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)            # x2[j..j+3] update
    addq    $4, %r11
    cmpq    %rbx, %r11
    jb      .Lvec

.Lreduce:
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0             # xmm0 = horizontal sum

    cmpq    %rdi, %r11
    jae     .Ldone

.Lscalar:
    vmovsd  (%rax,%r11,8), %xmm2
    vmulsd  (%rcx,%r11,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lscalar

.Ldone:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)            # x1[i] += sum
    leaq    (%rax,%rdi,8), %rax             # next row
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
