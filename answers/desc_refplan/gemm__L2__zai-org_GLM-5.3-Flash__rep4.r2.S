# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C = alpha*A*B + beta*C
# Row-major: A is ni x nk, B is nk x nj, C is ni x nj.
#
# Per row i of C, iterate over column blocks; for each block an inner loop
# over k accumulates beta*C[i][j..] + sum_k alpha*A[i][k]*B[k][j..] in
# registers, so C is read/written only once per row.

    .text
    .align 16
    .globl gemm
    .type gemm, @function
gemm:
    push    %rbx
    push    %r12

    mov     %rsi, %rbx
    and     $-8, %rbx               # rbx = nj & ~7  (end of 8-wide part)
    mov     %rsi, %r12
    and     $-4, %r12               # r12 = nj & ~3  (end of 4-wide part)

    vbroadcastsd %xmm0, %ymm0       # ymm0 = 4 x alpha (low lane = alpha kept)
    vbroadcastsd %xmm1, %ymm1       # ymm1 = 4 x beta  (low lane = beta kept)

.Lrow:                              # rdi = remaining rows of C
    xor     %eax, %eax              # j = 0

    # ---------- 8-wide column blocks: j = 0 .. (nj&~7)-1 ----------
    test    %rbx, %rbx
    jz      .Lj4
.Lj8_loop:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3     # acc0 = beta * C[i][j..j+3]
    vmovupd 32(%rcx,%rax,8), %ymm5
    vmulpd  %ymm1, %ymm5, %ymm5     # acc1 = beta * C[i][j+4..j+7]
    mov     %r9, %r10               # r10 -> row k of B (k = 0)
    xor     %r11d, %r11d
.Lk8:
    vbroadcastsd (%r8,%r11,8), %ymm2    # 4 x A[i][k]
    vmulpd  %ymm0, %ymm2, %ymm2         # 4 x (alpha * A[i][k])
    vmulpd  (%r10,%rax,8), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3         # acc0 += s * B[k][j..j+3]
    vmulpd  32(%r10,%rax,8), %ymm2, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5         # acc1 += s * B[k][j+4..j+7]
    lea     (%r10,%rsi,8), %r10         # next row of B
    inc     %r11
    cmp     %rdx, %r11
    jb      .Lk8
    vmovupd %ymm3, (%rcx,%rax,8)
    vmovupd %ymm5, 32(%rcx,%rax,8)
    add     $8, %rax
    cmp     %rbx, %rax
    jb      .Lj8_loop

    # ---------- 4-wide column blocks: j = (nj&~7) .. (nj&~4)-1 ----------
.Lj4:
    cmp     %r12, %rax
    jae     .Ljscal
.Lj4_loop:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3     # acc = beta * C[i][j..j+3]
    mov     %r9, %r10
    xor     %r11d, %r11d
.Lk4:
    vbroadcastsd (%r8,%r11,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  (%r10,%rax,8), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    lea     (%r10,%rsi,8), %r10
    inc     %r11
    cmp     %rdx, %r11
    jb      .Lk4
    vmovupd %ymm3, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %r12, %rax
    jb      .Lj4_loop

    # ---------- scalar columns: j = (nj&~4) .. nj-1 ----------
.Ljscal:
    cmp     %rsi, %rax
    jae     .Lrownext
.Ljscal_loop:
    movsd   (%rcx,%rax,8), %xmm3
    mulsd   %xmm1, %xmm3            # acc = beta * C[i][j]  (xmm1 low = beta)
    mov     %r9, %r10
    xor     %r11d, %r11d
.Lks:
    movsd   (%r8,%r11,8), %xmm2     # A[i][k]
    mulsd   %xmm0, %xmm2            # s = alpha * A[i][k]  (xmm0 low = alpha)
    mulsd   (%r10,%rax,8), %xmm2    # s * B[k][j]
    addsd   %xmm2, %xmm3
    lea     (%r10,%rsi,8), %r10
    inc     %r11
    cmp     %rdx, %r11
    jb      .Lks
    movsd   %xmm3, (%rcx,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Ljscal_loop

.Lrownext:
    lea     (%rcx,%rsi,8), %rcx     # next row of C (stride 8*nj)
    lea     (%r8,%rdx,8), %r8       # next row of A (stride 8*nk)
    dec     %rdi
    jnz     .Lrow

    pop     %r12
    pop     %rbx
    vzeroupper
    ret
