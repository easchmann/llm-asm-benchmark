#
# void trmm(long m, long n, double alpha, const double *A, double *B);
#
#   B <- alpha * (L^t * B)  with L the unit lower triangular matrix built from A.
#
#   Exact same operation order as the reference C loop (i, then j, then k),
#   so results are bit-identical (same additions in the same order).
#
#   System V:  rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
#   Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
#

    .text
    .globl  trmm
    .type   trmm, @function

trmm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---- arguments -> long lived registers -------------------------------
    movq    %rcx, %r8               # r8  = &B[i][0]      (i row of B)
    movq    %rdx, %r9               # r9  = &A[i][i]      (diagonal element)
    leaq    (,%rdi,8), %r15         # r15 = Ast = 8*m
    leaq    (,%rsi,8), %r14         # r14 = Bst = 8*n
    movq    %rsi, %r13              # r13 = n
    movq    %rdi, %r12              # r12 = rows still to do
    leaq    -1(%rdi), %rdi          # rdi = k count = m-1-i          (i = 0)
    vbroadcastsd %xmm0, %ymm15      # ymm15 = [alpha alpha alpha alpha]

    testq   %r12, %r12
    jz      .Ldone

    # =====================================================================
    #  row loop :  one iteration for every i = 0 .. m-1
    # =====================================================================
    .p2align 4
.Lrow:
    leaq    (%r8,%r14), %r10        # r10 = &B[i+1][0]
    leaq    (%r9,%r15), %rsi        # rsi = &A[i+1][i]
    movq    %r8, %rbp               # rbp = column cursor in row i of B

    # ---- main j loop : 16 columns at a time -----------------------------
    movq    %r13, %rcx
    shrq    $4, %rcx                # number of 16 column chunks
    jz      .Ltail

    .p2align 4
.Lchunk16:
    movq    %rsi, %rax              # A column cursor   (A[k][i])
    movq    %r10, %rbx              # B row   cursor    (B[k][..])
    movq    %rdi, %rdx              # k counter
    vmovupd (%rbp), %ymm0           # acc0 = B[i][j   ..j+3 ]
    vmovupd 32(%rbp), %ymm1         # acc1 = B[i][j+4 ..j+7 ]
    vmovupd 64(%rbp), %ymm2         # acc2 = B[i][j+8 ..j+11]
    vmovupd 96(%rbp), %ymm3         # acc3 = B[i][j+12..j+15]
    testq   %rdx, %rdx
    jz      .L16done

    .p2align 4
.L16k:
    vbroadcastsd (%rax), %ymm4      # a = A[k][i] broadcast
    addq    %r15, %rax              # k++  (next row of A)
    vmulpd  (%rbx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%rbx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  64(%rbx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  96(%rbx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    %r14, %rbx              # k++  (next row of B)
    decq    %rdx
    jnz     .L16k

.L16done:
    vmulpd  %ymm15, %ymm0, %ymm0    # * alpha
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm0, (%rbp)
    vmovupd %ymm1, 32(%rbp)
    vmovupd %ymm2, 64(%rbp)
    vmovupd %ymm3, 96(%rbp)
    addq    $128, %rbp
    addq    $128, %r10
    decq    %rcx
    jnz     .Lchunk16

    # ---- tail columns ---------------------------------------------------
.Ltail:
    testq   $8, %r13                # (n & 8) : 8 more columns ?
    jz      .Lno8
    movq    %rsi, %rax
    movq    %r10, %rbx
    movq    %rdi, %rdx
    vmovupd (%rbp), %ymm0
    vmovupd 32(%rbp), %ymm1
    testq   %rdx, %rdx
    jz      .L8done
.L8k:
    vbroadcastsd (%rax), %ymm4
    addq    %r15, %rax
    vmulpd  (%rbx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%rbx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    %r14, %rbx
    decq    %rdx
    jnz     .L8k
.L8done:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%rbp)
    vmovupd %ymm1, 32(%rbp)
    addq    $64, %rbp
    addq    $64, %r10
.Lno8:

    testq   $4, %r13                # (n & 4) : 4 more columns ?
    jz      .Lno4
    movq    %rsi, %rax
    movq    %r10, %rbx
    movq    %rdi, %rdx
    vmovupd (%rbp), %ymm0
    testq   %rdx, %rdx
    jz      .L4done
.L4k:
    vbroadcastsd (%rax), %ymm4
    addq    %r15, %rax
    vmulpd  (%rbx), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    %r14, %rbx
    decq    %rdx
    jnz     .L4k
.L4done:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp)
    addq    $32, %rbp
    addq    $32, %r10
.Lno4:

    movq    %r13, %r11              # (n & 3) : 1..3 scalar columns
    andq    $3, %r11
    jz      .Lnext
.Lcol:
    movq    %rsi, %rax
    movq    %r10, %rbx
    movq    %rdi, %rdx
    vmovsd  (%rbp), %xmm0
    testq   %rdx, %rdx
    jz      .Lcdone
.Lck:
    vmovsd  (%rax), %xmm4
    addq    %r15, %rax
    vmulsd  (%rbx), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    %r14, %rbx
    decq    %rdx
    jnz     .Lck
.Lcdone:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp)
    addq    $8, %rbp
    addq    $8, %r10
    decq    %r11
    jnz     .Lcol

    # ---- next i --------------------------------------------------------
.Lnext:
    decq    %rdi                    # L  = m-i-2 for the next row
    addq    %r14, %r8               # &B[i+1][0]
    addq    %r15, %r9               # &A[i+1][i+1]
    addq    $8, %r9
    decq    %r12
    jnz     .Lrow

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
