# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Single pass over A, row by row:
#   x1[i] += dot(A[i,:], y_1)
#   x2[j] += A[i,j] * y_2[i]   for all j

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r10
    andq    $-4, %r10               # r10 = n rounded down to a multiple of 4
    xorl    %eax, %eax              # i = 0

.Lrow:
    vbroadcastsd (%r8,%rax,8), %ymm1    # ymm1 = y_2[i] in all four lanes
    vxorpd  %ymm0, %ymm0, %ymm0         # vector dot-product accumulator
    vxorpd  %xmm5, %xmm5, %xmm5         # scalar accumulator for the tail
    xorl    %r11d, %r11d                # j = 0

    cmpq    $0, %r10
    je      .Ltail_check

.Lvec:
    vmovupd (%r9,%r11,8), %ymm2         # A[i, j..j+3]
    vmulpd  (%rcx,%r11,8), %ymm2, %ymm3 # A * y_1
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm2, %ymm1, %ymm4         # A * y_2[i]
    vaddpd  (%rdx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)        # x2[j..j+3] += ...
    addq    $4, %r11
    cmpq    %r10, %r11
    jb      .Lvec

.Ltail_check:
    cmpq    %rdi, %r11
    jae     .Lreduce

.Ltail:
    vmovsd  (%r9,%r11,8), %xmm2
    vmulsd  (%rcx,%r11,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    vmulsd  %xmm2, %xmm1, %xmm4
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Ltail

.Lreduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)        # x1[i] += dot

    leaq    (%r9,%rdi,8), %r9           # advance to next row of A
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lrow

    vzeroupper
.Ldone:
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
