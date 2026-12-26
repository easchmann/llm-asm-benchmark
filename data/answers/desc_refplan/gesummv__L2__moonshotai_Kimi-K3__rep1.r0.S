    .text
    .globl  gesummv
    .type   gesummv, @function
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta,
# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
gesummv:
    movq    %rdi, %rax              # rax = n & -4 (vector loop bound)
    andq    $-4, %rax
    xorl    %r10d, %r10d            # i = 0
.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone
    vxorpd  %ymm2, %ymm2, %ymm2     # A-row accumulator
    vxorpd  %ymm3, %ymm3, %ymm3     # B-row accumulator
    xorl    %r11d, %r11d            # j = 0
.Lvec_loop:
    cmpq    %rax, %r11
    jge     .Lvec_done
    vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5    # A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd (%rdx,%r11,8), %ymm5    # B[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $4, %r11
    jmp     .Lvec_loop
.Lvec_done:
    # horizontal sum of ymm2 into xmm2 (low lane)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    # horizontal sum of ymm3 into xmm3 (low lane)
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lscalar_done
    vmovsd  (%r8,%r11,8), %xmm4     # x[j]
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %r11
    jmp     .Lscalar_loop
.Lscalar_done:
    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = (A x)[i]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * (A x)[i]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * (B x)[i]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)     # y[i] = alpha*Ax + beta*Bx
    leaq    (%rsi,%rdi,8), %rsi     # next row of A
    leaq    (%rdx,%rdi,8), %rdx     # next row of B
    incq    %r10
    jmp     .Lrow_loop
.Ldone:
    vzeroupper
    ret
    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
