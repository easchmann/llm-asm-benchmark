    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n rounded down to multiple of 4
    xorq    %r11, %r11             # r11 = j (row index)

.Louter:
    vbroadcastsd (%r8,%r11,8), %ymm1   # ymm1 = y_2[j] broadcast
    vxorpd  %ymm0, %ymm0, %ymm0        # dot accumulator
    xorq    %r10, %r10                 # r10 = k (column index)

    testq   %rax, %rax
    je      .Lreduce

.Lvloop:
    vmovupd (%r9,%r10,8), %ymm2        # A[j][k..k+3]
    vmulpd  (%rcx,%r10,8), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0        # acc += A*y_1
    vmulpd  %ymm1, %ymm2, %ymm4        # A*y_2[j]
    vaddpd  (%rdx,%r10,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r10,8)       # x2[k..] += A*y_2[j]
    addq    $4, %r10
    cmpq    %rax, %r10
    jb      .Lvloop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

.Ltail:
    cmpq    %rdi, %r10
    jae     .Lendrow
    vmovsd  (%r9,%r10,8), %xmm2
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  (%rdx,%r10,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r10,8)
    incq    %r10
    jmp     .Ltail

.Lendrow:
    vaddsd  (%rsi,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r11,8)       # x1[j] += dot
    leaq    (%r9,%rdi,8), %r9          # next row of A
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Louter

    vzeroupper
.Ldone:
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
