    .text
    .globl mvt
    .type mvt, @function
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %r9, %r10              # r10 = pointer to current row of A
    xorq    %r11, %r11             # r11 = row index j
    movq    %rdi, %rax
    andq    $-4, %rax              # rax = n rounded down to multiple of 4

.Lrow:
    vbroadcastsd (%r8,%r11,8), %ymm1   # ymm1 = y_2[j] broadcast
    vxorpd  %ymm0, %ymm0, %ymm0        # dot accumulator
    xorq    %r9, %r9                   # k = 0

    cmpq    %rax, %r9
    jge     .Lvec_done
.Lvec:
    vmovupd (%r10,%r9,8), %ymm2        # A[j][k..k+3]
    vmulpd  (%rcx,%r9,8), %ymm2, %ymm3 # * y_1[k..]
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm2, %ymm4        # A[j][k..] * y_2[j]
    vaddpd  (%rdx,%r9,8), %ymm4, %ymm4 # + x2[k..]
    vmovupd %ymm4, (%rdx,%r9,8)
    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvec
.Lvec_done:
    # horizontal reduction of ymm0 into xmm0[0]
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    cmpq    %rdi, %r9
    jge     .Ltail_done
.Ltail:
    vmovsd  (%r10,%r9,8), %xmm2
    vmulsd  (%rcx,%r9,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  (%rdx,%r9,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r9,8)
    incq    %r9
    cmpq    %rdi, %r9
    jl      .Ltail
.Ltail_done:
    vaddsd  (%rsi,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r11,8)       # x1[j] += dot

    leaq    (%r10,%rdi,8), %r10        # next row
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    vzeroupper
.Ldone:
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
