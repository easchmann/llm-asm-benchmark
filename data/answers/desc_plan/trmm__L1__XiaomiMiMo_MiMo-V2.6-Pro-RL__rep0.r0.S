# trmm(m, n, alpha, A, B)  --  System V AMD64, GNU as (AT&T)
#
#   A : m x m, row-major, unit lower triangular (only A[k][i], k > i, read)
#   B : m x n, row-major, overwritten in place
#
#   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
#
# Rows i are processed strictly in increasing order, so the rows still read
# (k > i) have not been modified yet.
#
# No FMA is used: every product and every add is a separate operation, so the
# rounding is identical to a naive scalar C reference written as
#   sum += A[k][i] * B[k][j];  B[i][j] = alpha * (B[i][j] + sum);
#
# (Note: the plan's initial value of pA_k, "A0 + 8 + AS", was off by one
#  element; the correct start of the k-loop for i = 0 is &A[1][0] = A0 + AS.
#  The per-row step AS + 8 was correct and is kept.)

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # ---- setup -------------------------------------------------------
        vmovapd %xmm0, %xmm14           # scalar copy of alpha (reg #14 kept free)
        vbroadcastsd %xmm0, %ymm15      # ymm15 = {alpha,alpha,alpha,alpha}

        movq    %rdi, %r12
        salq    $3, %r12                # r12 = AS = 8*m  (row stride of A)
        movq    %rsi, %rbx
        salq    $3, %rbx                # rbx = BS = 8*n  (row stride of B)

        movq    %rcx, %r13              # r13 = &B[i][0]        (i = 0)
        leaq    (%rdx,%r12), %r14       # r14 = &A[i+1][i]      (i = 0 -> &A[1][0])
        leaq    -1(%rdi), %r15          # r15 = kc = m-1-i      (i = 0 -> m-1)

# ---------------- outer loop over rows i = 0 .. m-1 -----------------------
.Lrows:
        movq    %r13, %r11              # r11 = &B[i][0]  (column cursor, row i)
        movq    %rsi, %rax
        shrq    $2, %rax                # rax = nvec = n/4
        testq   %rax, %rax
        jz      .Ltail_setup

# ---------------- vector blocks: 4 columns each ---------------------------
.Lvecblock:
        vpxor   %ymm0, %ymm0, %ymm0     # acc = 0
        movq    %r14, %r8               # r8 = &A[i+1][i]
        leaq    (%r11,%rbx), %r9        # r9 = &B[i+1][j]
        movq    %r15, %r10              # r10 = kc = m-1-i
        testq   %r10, %r10
        jz      .Lkdone

.Lkloop:
        vbroadcastsd (%r8), %ymm1       # ymm1 = A[k][i]  broadcast
        vmovupd (%r9), %ymm2            # ymm2 = B[k][j..j+3]
        vmulpd  %ymm1, %ymm2, %ymm2     # ymm2 = A[k][i] * B[k][j..j+3]
        vaddpd  %ymm2, %ymm0, %ymm0     # acc += product
        addq    %r12, %r8               # next k of column i of A
        addq    %rbx, %r9               # next row of B
        decq    %r10
        jnz     .Lkloop

.Lkdone:
        vmovupd (%r11), %ymm2           # ymm2 = B[i][j..j+3]
        vaddpd  %ymm0, %ymm2, %ymm2     # ymm2 = B[i][..] + sum
        vmulpd  %ymm15, %ymm2, %ymm2    # ymm2 = alpha * (...)
        vmovupd %ymm2, (%r11)           # store back
        addq    $32, %r11               # next group of 4 columns
        decq    %rax
        jnz     .Lvecblock

# ---------------- scalar tail: n % 4 columns ------------------------------
.Ltail_setup:
        movq    %rsi, %r10
        andq    $3, %r10                # r10 = n % 4
        jz      .Lnextrow

.Ltail:
        vpxor   %xmm1, %xmm1, %xmm1     # acc = 0
        movq    %r14, %r8               # &A[i+1][i]
        leaq    (%r11,%rbx), %r9        # &B[i+1][j]
        movq    %r15, %rax              # kc = m-1-i
        testq   %rax, %rax
        jz      .Ltdone

.Ltloop:
        vmovsd  (%r8), %xmm2            # A[k][i]
        vmovsd  (%r9), %xmm3            # B[k][j]
        vmulsd  %xmm2, %xmm3, %xmm3     # A[k][i] * B[k][j]
        vaddsd  %xmm3, %xmm1, %xmm1     # acc += product
        addq    %r12, %r8
        addq    %rbx, %r9
        decq    %rax
        jnz     .Ltloop

.Ltdone:
        vmovsd  (%r11), %xmm2           # B[i][j]
        vaddsd  %xmm1, %xmm2, %xmm2     # B[i][j] + sum
        vmulsd  %xmm14, %xmm2, %xmm2    # alpha * (...)
        vmovsd  %xmm2, (%r11)
        addq    $8, %r11                # next column
        decq    %r10
        jnz     .Ltail

# ---------------- next row i = i+1 ---------------------------------------
.Lnextrow:
        addq    %rbx, %r13              # &B[i+1][0]
        leaq    (%r14,%r12), %r14
        addq    $8, %r14                # &A[i+2][i+1]  (step AS + 8)
        decq    %r15                    # kc  -> m-1-(i+1)
        decq    %rdi                    # rows left
        jnz     .Lrows

        # ---------------- epilogue ---------------------------------------
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
