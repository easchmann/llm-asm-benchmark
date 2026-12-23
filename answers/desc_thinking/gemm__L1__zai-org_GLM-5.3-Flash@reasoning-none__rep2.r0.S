# =====================================================================
#  void gemm(long ni, long nj, long nk, double alpha, double beta,
#            double *C, const double *A, const double *B)
#
#  For every row i of C:
#      C[i][j] = beta * C[i][j]                      (j = 0..nj-1)
#      for k = 0..nk-1:
#          C[i][j] += alpha * A[i][k] * B[k][j]
#
#  Row-major, C updated in place.  The per-element floating-point
#  evaluation order matches the scalar reference exactly:
#  beta*C rounded once, then per k: (alpha*A[i][k]) rounded,
#  times B[k][j] rounded, added to the accumulator in k order.
#  (Therefore no FMA and no reassociation is used.)
#
#  GNU assembler, AT&T syntax, x86-64 System V ABI, Linux.
#  Uses plain AVX (256-bit) only: no AVX2, no FMA, no AVX-512.
#
#  Register usage:
#    rdi  rows remaining          rbx  columns left in current row
#    rbp  nk                      r13  nj
#    rdx  nj*8 (B/C row stride)   rcx  nk*8 (A row stride)
#    r8   current A row           r9   B base      r12  current C row
#    r10  walking B row pointer   r11  column index (in doubles)
#    ymm6 alpha broadcast         ymm7 beta broadcast
#    xmm0/xmm1 keep scalar alpha/beta for the scalar remainder path
# =====================================================================
        .text
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        sub     $16, %rsp               # stack scratch for alpha / beta

        # args: rdi=ni  rsi=nj  rdx=nk  xmm0=alpha  xmm1=beta
        #       rcx=C   r8=A    r9=B
        vmovsd  %xmm0, (%rsp)           # save alpha / beta ...
        vmovsd  %xmm1, 8(%rsp)
        vbroadcastsd (%rsp), %ymm6      # ymm6 = alpha x 4
        vbroadcastsd 8(%rsp), %ymm7     # ymm7 = beta x 4

        mov     %rsi, %r13              # r13 = nj (reset for each row)
        mov     %rdx, %rbp              # rbp = nk
        mov     %rcx, %r12              # r12 = current C row pointer
        # r8 = current A row pointer, r9 = B base pointer

        mov     %rsi, %rdx
        shl     $3, %rdx                # rdx = nj*8 (B row stride = C row stride)
        mov     %rbp, %rcx
        shl     $3, %rcx                # rcx = nk*8 (A row stride)

        test    %rdi, %rdi
        jz      .Lend

# ---------------------------------------------------------------- main row loop
        .p2align 4
.Lrow:
        mov     %r13, %rbx              # rbx = columns still to process
        xor     %r11, %r11              # r11 = column offset (in doubles)

# ------------------------- 16 columns per pass (4 accumulators) ---------
        .p2align 4
.Lw16:
        cmp     $16, %rbx
        jb      .Lw8
        vmovupd (%r12,%r11,8), %ymm4
        vmulpd  %ymm4, %ymm7, %ymm4     # acc0 = beta * C[ j .. j+3 ]
        vmovupd 32(%r12,%r11,8), %ymm5
        vmulpd  %ymm5, %ymm7, %ymm5     # acc1 = beta * C[ j+4 .. j+7 ]
        vmovupd 64(%r12,%r11,8), %ymm8
        vmulpd  %ymm8, %ymm7, %ymm8     # acc2 = beta * C[ j+8 .. j+11 ]
        vmovupd 96(%r12,%r11,8), %ymm9
        vmulpd  %ymm9, %ymm7, %ymm9     # acc3 = beta * C[ j+12 .. j+15 ]
        lea     (%r9,%r11,8), %r10      # r10 -> B[0][j]
        xor     %eax, %eax
        .p2align 4
.Lk16:
        vbroadcastsd (%r8,%rax,8), %ymm2    # A[i][k] -> all lanes
        vmulpd  %ymm2, %ymm6, %ymm2         # alpha * A[i][k]
        vmulpd  (%r10), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm4
        vmulpd  32(%r10), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm5, %ymm5
        vmulpd  64(%r10), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm8, %ymm8
        vmulpd  96(%r10), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm9, %ymm9
        add     %rdx, %r10                  # next row of B
        inc     %rax
        cmp     %rbp, %rax
        jb      .Lk16
        vmovupd %ymm4, (%r12,%r11,8)
        vmovupd %ymm5, 32(%r12,%r11,8)
        vmovupd %ymm8, 64(%r12,%r11,8)
        vmovupd %ymm9, 96(%r12,%r11,8)
        add     $16, %r11
        sub     $16, %rbx
        jmp     .Lw16

# ------------------------- 8 columns per pass (2 accumulators) ----------
        .p2align 4
.Lw8:
        cmp     $8, %rbx
        jb      .Lw4
        vmovupd (%r12,%r11,8), %ymm4
        vmulpd  %ymm4, %ymm7, %ymm4     # acc0 = beta * C[ j .. j+3 ]
        vmovupd 32(%r12,%r11,8), %ymm5
        vmulpd  %ymm5, %ymm7, %ymm5     # acc1 = beta * C[ j+4 .. j+7 ]
        lea     (%r9,%r11,8), %r10
        xor     %eax, %eax
        .p2align 4
.Lk8:
        vbroadcastsd (%r8,%rax,8), %ymm2
        vmulpd  %ymm2, %ymm6, %ymm2
        vmulpd  (%r10), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm4
        vmulpd  32(%r10), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm5, %ymm5
        add     %rdx, %r10
        inc     %rax
        cmp     %rbp, %rax
        jb      .Lk8
        vmovupd %ymm4, (%r12,%r11,8)
        vmovupd %ymm5, 32(%r12,%r11,8)
        add     $8, %r11
        sub     $8, %rbx
        jmp     .Lw8

# ------------------------- 4 columns per pass (1 accumulator) -----------
        .p2align 4
.Lw4:
        cmp     $4, %rbx
        jb      .Lrem
        vmovupd (%r12,%r11,8), %ymm4
        vmulpd  %ymm4, %ymm7, %ymm4     # acc = beta * C[ j .. j+3 ]
        lea     (%r9,%r11,8), %r10
        xor     %eax, %eax
        .p2align 4
.Lk4:
        vbroadcastsd (%r8,%rax,8), %ymm2
        vmulpd  %ymm2, %ymm6, %ymm2
        vmulpd  (%r10), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm4
        add     %rdx, %r10
        inc     %rax
        cmp     %rbp, %rax
        jb      .Lk4
        vmovupd %ymm4, (%r12,%r11,8)
        add     $4, %r11
        sub     $4, %rbx
        jmp     .Lw4

# ------------------------- scalar remainder (1..3 columns) --------------
        .p2align 4
.Lrem:
        test    %rbx, %rbx
        jz      .Lnext
.Lcol:
        vmovsd  (%r12,%r11,8), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm2     # c = beta * C[i][j]
        lea     (%r9,%r11,8), %r10
        xor     %eax, %eax
        .p2align 4
.Lkel:
        vmovsd  (%r8,%rax,8), %xmm3     # A[i][k]
        vmulsd  %xmm3, %xmm0, %xmm3     # alpha * A[i][k]
        vmulsd  (%r10), %xmm3, %xmm3    # (alpha*A[i][k]) * B[k][j]
        vaddsd  %xmm3, %xmm2, %xmm2
        add     %rdx, %r10
        inc     %rax
        cmp     %rbp, %rax
        jb      .Lkel
        vmovsd  %xmm2, (%r12,%r11,8)
        inc     %r11
        dec     %rbx
        jnz     .Lcol

.Lnext:
        add     %rdx, %r12              # next row of C
        add     %rcx, %r8               # next row of A
        dec     %rdi
        jnz     .Lrow

.Lend:
        vzeroupper
        add     $16, %rsp
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
