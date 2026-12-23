    .text
    .globl  atax
    .type   atax, @function
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
# r10 = column index j, r11 = n & -4 (end of vector part)
atax:
    movq    %rsi, %r11
    andq    $-4, %r11

    # ---- clear y[0..n-1] (initial contents are undefined) ----
    vxorpd  %ymm5, %ymm5, %ymm5
    xorq    %r10, %r10
1:  cmpq    %r11, %r10
    jge     2f
    vmovupd %ymm5, (%r8,%r10,8)     # y[j..j+3] = 0
    addq    $4, %r10
    jmp     1b
2:  cmpq    %rsi, %r10
    jge     3f
    vmovsd  %xmm5, (%r8,%r10,8)     # y[j] = 0
    addq    $1, %r10
    jmp     2b
3:
    # ---- row loop: rdi = rows left, rdx = &A[i][0], r9 = &tmp[i] ----
.Lrow:
    # dot product: s = sum_j A[i][j] * x[j], 4 lanes of ymm0
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10
1:  cmpq    %r11, %r10
    jge     2f
    vmovupd (%rdx,%r10,8), %ymm1    # A[i][j..j+3]
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     1b
2:  # fold four lanes into the low scalar lane of xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    # scalar remainder of the dot product
1:  cmpq    %rsi, %r10
    jge     2f
    vmovsd  (%rdx,%r10,8), %xmm1    # A[i][j]
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r10
    jmp     1b
2:
    # tmp[i] = s, and broadcast s into all lanes of ymm1
    vmovsd  %xmm0, (%r9)
    vbroadcastsd (%r9), %ymm1
    # rank-1 update: y[j] += A[i][j] * s
    xorq    %r10, %r10
1:  cmpq    %r11, %r10
    jge     2f
    vmovupd (%rdx,%r10,8), %ymm2    # A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r8,%r10,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)     # y[j..j+3] += A[i][j..j+3] * s
    addq    $4, %r10
    jmp     1b
2:  cmpq    %rsi, %r10
    jge     3f
    vmovsd  (%rdx,%r10,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r8,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)     # y[j] += A[i][j] * s
    addq    $1, %r10
    jmp     2b
3:
    # advance to next row
    leaq    (%rdx,%rsi,8), %rdx     # rdx += 8*n
    addq    $8, %r9                 # r9  -> &tmp[i+1]
    decq    %rdi
    jnz     .Lrow

    vzeroupper
    ret
    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
