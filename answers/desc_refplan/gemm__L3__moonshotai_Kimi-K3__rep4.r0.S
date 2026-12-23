    .text
    .globl  gemm
    .type   gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
#   xmm0 = alpha, xmm1 = beta
#
# Register use:
#   rbx  = nj & -4 (end of the 4-wide vector part over columns)
#   rdi  = remaining rows of C
#   rcx  = pointer to current row of C   (advances by 8*nj per row)
#   r8   = pointer to current row of A   (advances by 8*nk per row)
#   r9   = base of B (unchanged)
#   r10  = pointer to row k of B         (advances by 8*nj per k)
#   r11  = k
#   rax  = column index j
#   ymm5 = beta broadcast to 4 lanes
#   ymm2 = broadcast of alpha * A[i][k]
#   ymm3, ymm4 = temporaries (xmm3, xmm4 for the scalar parts)

gemm:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = nj & ~3

    vbroadcastsd %xmm1, %ymm5       # ymm5 = {beta, beta, beta, beta}

.Lrow_loop:
    testq   %rdi, %rdi
    jle     .Ldone

    # ---- (a) scale current row of C by beta ----
    xorq    %rax, %rax              # j = 0
.Lscale_vec:
    cmpq    %rbx, %rax              # while j < nj & -4
    jge     .Lscale_scalar
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lscale_vec
.Lscale_scalar:
    cmpq    %rsi, %rax              # while j < nj
    jge     .Lk_init
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscale_scalar

    # ---- (b) accumulate alpha * A[i][k] * B[k][j] into C[i][j] ----
.Lk_init:
    xorq    %r11, %r11              # k = 0
    movq    %r9, %r10               # r10 = &B[0][0]
.Lk_loop:
    cmpq    %rdx, %r11              # while k < nk
    jge     .Lnext_row

    vmovsd  (%r8,%r11,8), %xmm2     # A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2     # s = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2       # ymm2 = {s, s, s, s}

    xorq    %rax, %rax              # j = 0
.Lk_vec:
    cmpq    %rbx, %rax              # while j < nj & -4
    jge     .Lk_scalar
    vmovupd (%r10,%rax,8), %ymm3    # B[k][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3     # s * B[k][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm4    # C[i][j..j+3]
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lk_vec
.Lk_scalar:
    cmpq    %rsi, %rax              # while j < nj
    jge     .Lk_next
    vmovsd  (%r10,%rax,8), %xmm3    # B[k][j]
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rcx,%rax,8), %xmm4    # C[i][j]
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lk_scalar
.Lk_next:
    leaq    (%r10,%rsi,8), %r10     # r10 += 8*nj  (next row of B)
    incq    %r11
    jmp     .Lk_loop

    # ---- (c) advance to the next row ----
.Lnext_row:
    leaq    (%rcx,%rsi,8), %rcx     # C row += 8*nj
    leaq    (%r8,%rdx,8), %r8       # A row += 8*nk
    decq    %rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
