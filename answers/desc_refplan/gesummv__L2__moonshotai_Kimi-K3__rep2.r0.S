    .text
    .globl  gesummv
    .type   gesummv, @function
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta,
# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
gesummv:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n & -4: end of vectorized columns
    xorl    %r10d, %r10d            # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator for A row
    vxorpd  %ymm3, %ymm3, %ymm3     # accumulator for B row
    xorl    %r11d, %r11d            # j = 0

.Lvec_loop:
    cmpq    %rax, %r11
    jge     .Lvec_done
    vmovupd (%r8,%r11,8), %ymm4     # x[j..j+3]
    vmovupd (%rsi,%r11,8), %ymm5    # A[i][j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd (%rdx,%r11,8), %ymm5    # B[i][j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $4, %r11
    jmp     .Lvec_loop
.Lvec_done:

    # reduce ymm2 / ymm3 to scalar in their low lanes
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     # xmm2[0] = sum of 4 lanes
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3     # xmm3[0] = sum of 4 lanes

.Lscalar_loop:                      # remaining columns (n not multiple of 4)
    cmpq    %rdi, %r11
    jge     .Lscalar_done
    vmovsd  (%r8,%r11,8), %xmm4     # x[j]
    vmovsd  (%rsi,%r11,8), %xmm5    # A[i][j]
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  (%rdx,%r11,8), %xmm5    # B[i][j]
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %r11
    jmp     .Lscalar_loop
.Lscalar_done:

    vmovsd  %xmm2, (%rcx,%r10,8)    # tmp[i] = (A x)[i]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * (A x)[i]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * (B x)[i]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)     # y[i] = alpha*(A x)[i] + beta*(B x)[i]

    leaq    (%rsi,%rdi,8), %rsi     # advance to next row of A
    leaq    (%rdx,%rdi,8), %rdx     # advance to next row of B
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
