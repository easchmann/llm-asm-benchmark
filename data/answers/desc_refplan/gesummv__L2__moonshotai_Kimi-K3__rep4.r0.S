# gesummv.S
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 argument registers:
#   n     = rdi
#   alpha = xmm0
#   beta  = xmm1
#   A     = rsi
#   B     = rdx
#   tmp   = rcx
#   x     = r8
#   y     = r9
#
# y = alpha * (A x) + beta * (B x);  tmp[i] receives (A x)[i].
# Only caller-saved registers are used, so nothing is saved/restored.

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n rounded down to a multiple of 4

    xorq    %r10, %r10              # r10 = i = 0
.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2     # ymm2 = running sum for row of A
    vxorpd  %ymm3, %ymm3, %ymm3     # ymm3 = running sum for row of B

    xorq    %r11, %r11              # r11 = j = 0

.Lvec_loop:
    cmpq    %rax, %r11              # while j < (n & -4)
    jge     .Lvec_done
    vmovupd (%r8,%r11,8), %ymm4     # ymm4 = x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5    # ymm5 = A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # accumulate A products
    vmovupd (%rdx,%r11,8), %ymm5    # ymm5 = B[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3     # accumulate B products
    addq    $4, %r11
    jmp     .Lvec_loop
.Lvec_done:

    # horizontal reduction of ymm2: scalar sum lands in lowest lane of xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # horizontal reduction of ymm3 into lowest lane of xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

.Lscalar_loop:
    cmpq    %rdi, %r11              # remaining columns j < n
    jge     .Lscalar_done
    vmovsd  (%r8,%r11,8), %xmm4     # xmm4 = x[j]
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     # A sum += A[i][j] * x[j]
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3     # B sum += B[i][j] * x[j]
    incq    %r11
    jmp     .Lscalar_loop
.Lscalar_done:

    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = (A x)[i]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * (A x)[i]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta  * (B x)[i]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)     # y[i] = alpha*Ax + beta*Bx

    leaq    (%rsi,%rdi,8), %rsi     # advance A to next row (row stride = 8*n)
    leaq    (%rdx,%rdi,8), %rdx     # advance B to next row

    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
