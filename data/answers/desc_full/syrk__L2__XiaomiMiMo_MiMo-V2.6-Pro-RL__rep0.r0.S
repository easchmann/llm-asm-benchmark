#
#  void syrk(long n, long m, double alpha, double beta,
#            double *C, const double *A)
#
#  C = alpha * A * A^t + beta * C     (only j <= i, i.e. lower triangle)
#
#  System V AMD64 arguments:
#      rdi = n,  rsi = m,  xmm0 = alpha,  xmm1 = beta,
#      rdx = C,  rcx = A
#
#  Algorithm: for every row i (0..n-1) and every column j (0..i)
#      dot       = sum_k A[i][k] * A[j][k]
#      C[i][j]   = alpha * dot + beta * C[i][j]
#  The dot product is evaluated with 4x-unrolled 256-bit AVX code,
#  with 256-bit and scalar tails.  Nothing is written above the diagonal.
#
#  Register use inside the loops:
#      r15    rows still to process (n ... 1)
#      r14    m                       (dot product length)
#      r13    8*m                     (row stride of A)
#      r12    8*n                     (row stride of C)
#      r11    &A[i][0]
#      r10    &C[i][0]
#      rax    &A[i+1][0]              (exclusive end of the column sweep)
#      rbx    &A[j][0]                (sweeps rows 0 .. i of A)
#      rcx    &C[i][j]
#      rsi, rdx   scratch inside the dot product
#      xmm12  alpha,  xmm14  beta
#

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              # r15 = number of rows left
        movq    %rsi, %r14              # r14 = m
        leaq    (,%rsi,8), %r13         # r13 = 8*m   (A row stride)
        leaq    (,%rdi,8), %r12         # r12 = 8*n   (C row stride)
        movq    %rcx, %r8               # r8  = A (base)
        movq    %rcx, %r11              # r11 = &A[i][0]
        movq    %rdx, %r10              # r10 = &C[i][0]
        vmovapd %xmm0, %xmm12           # alpha
        vmovapd %xmm1, %xmm14           # beta

        .p2align 4
.Lrow:
        leaq    (%r11,%r13), %rax       # rax = &A[i+1][0]
        movq    %r8, %rbx               # rbx = &A[0][0]   (sweeps j = 0 .. i)
        movq    %r10, %rcx              # rcx = &C[i][0]

        .p2align 4
.Lcol:
        # ---------- dot = sum_k A[i][k] * A[j][k] ----------
        movq    %r11, %rsi              # rsi = scan pointer into row i
        movq    %r14, %rdx              # rdx = remaining length (m)
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm13, %ymm13, %ymm13 # scalar tail accumulator

        cmpq    $16, %rdx
        jb      .Ltail4

        .p2align 4
.Lvec16:                                # 16 doubles per iteration
        vmovupd (%rsi), %ymm4
        vmovupd (%rbx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi), %ymm4
        vmovupd 32(%rbx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%rsi), %ymm4
        vmovupd 64(%rbx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%rsi), %ymm4
        vmovupd 96(%rbx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rbx              # rbx also sweeps the rows of A
        subq    $16, %rdx
        cmpq    $16, %rdx
        jae     .Lvec16

.Ltail4:                                # 4 doubles per iteration
        cmpq    $4, %rdx
        jb      .Ltail1
        vmovupd (%rsi), %ymm4
        vmovupd (%rbx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rbx
        subq    $4, %rdx
        jmp     .Ltail4

.Ltail1:                                # scalar remainder
        testq   %rdx, %rdx
        jz      .Lreduce
        vmovsd  (%rsi), %xmm4
        vmovsd  (%rbx), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm13, %xmm13
        addq    $8, %rsi
        addq    $8, %rbx
        decq    %rdx
        jmp     .Ltail1

.Lreduce:                               # horizontal sum -> xmm0[0]
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vaddsd  %xmm13, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0     # xmm0 = dot

        # ---------- C[i][j] = alpha * dot + beta * C[i][j] ----------
        vmulsd  (%rcx), %xmm14, %xmm4   # beta * C[i][j]
        vmulsd  %xmm12, %xmm0, %xmm5    # alpha * dot
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%rcx)

        addq    $8, %rcx                # next column
        cmpq    %rax, %rbx              # past row i of A?
        jne     .Lcol

        addq    %r12, %r10              # next row of C
        addq    %r13, %r11              # next row of A
        decq    %r15
        jne     .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
