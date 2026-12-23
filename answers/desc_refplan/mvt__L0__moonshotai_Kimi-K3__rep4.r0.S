    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to multiple of 4
    xorl    %r10d, %r10d            # i = 0

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator for A[i][:] . y_1[:]
    vbroadcastsd (%r8,%r10,8), %ymm3 # ymm3 = y_2[i] in all 4 lanes
    xorl    %r11d, %r11d            # j = 0
    testq   %rax, %rax
    jle     .Lreduce                # no vector part if n < 4

.Lvec:
    vmovupd (%r9,%r11,8), %ymm4     # A[i][j..j+3]
    vmovupd (%rcx,%r11,8), %ymm5    # y_1[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # ymm2 += A * y_1
    vmulpd  %ymm3, %ymm4, %ymm4     # A * y_2[i]
    vaddpd  (%rdx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)    # x2[j..j+3] += A * y_2[i]
    addq    $4, %r11
    cmpq    %rax, %r11
    jb      .Lvec

.Lreduce:
    vextractf128 $1, %ymm2, %xmm4   # fold 4 lanes into one scalar
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # xmm2 = sum of lanes

.Lscal:                             # tail columns j = rax .. n-1
    cmpq    %rdi, %r11
    jae     .Lscal_done
    vmovsd  (%r9,%r11,8), %xmm4     # A[i][j]
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     # sum += A[i][j] * y_1[j]
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)    # x2[j] += A[i][j] * y_2[i]
    incq    %r11
    jmp     .Lscal

.Lscal_done:
    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r10,8)    # x1[i] += dot(A[i][:], y_1)
    leaq    (%r9,%rdi,8), %r9       # advance row pointer by 8*n bytes
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
