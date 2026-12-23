#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D);
#
#       tmp = alpha * A * B        (ni x nk) * (nk x nj) -> ni x nj
#       D   = beta * D + tmp * C   (ni x nj) * (nj x nl) -> ni x nl
#
# System V ABI:  rdi=ni  rsi=nj  rdx=nk  rcx=nl  xmm0=alpha  xmm1=beta
#                [rsp+8]=tmp [rsp+16]=A [rsp+24]=B [rsp+32]=C [rsp+40]=D
# After the 6 pushes these are at [rsp+56]=tmp [rsp+64]=A [rsp+72]=B
#                                 [rsp+80]=C [rsp+88]=D
#
# Inner product accumulation is done in k order exactly as in the C code, so
# the results are identical to a straightforward compilation of the C loops
# (only the j dimension is vectorised, 8 elements at a time with 4-wide and
# scalar tails).
#

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              # r12 = ni
        movq    %rsi, %r13              # r13 = nj
        movq    %rdx, %r14              # r14 = nk
        movq    %rcx, %r15              # r15 = nl

        vbroadcastsd %xmm0, %ymm15      # ymm15 = alpha
        vbroadcastsd %xmm1, %ymm13      # ymm13 = beta (kept for pass 2)

        # ==================================================================
        # pass 1 :  tmp = alpha * A * B
        #   r9  = write cursor into tmp row
        #   rbp = &A[i][k] row start           r11 = &A[i][nk] (row end)
        #   rdi = &B[0][0]                     r8  = &B[0][jb] (j-block)
        #   r10 = moving &A[i][k]              rax = moving &B[k][jb]
        # ==================================================================
        movq    56(%rsp), %r9           # &tmp[0][0]
        movq    64(%rsp), %rbp          # &A[0][0]
        movq    72(%rsp), %rdi          # &B[0][0]
        movq    %r12, %rcx              # i counter

        .p2align 4
.Li1:
        leaq    (%rbp,%r14,8), %r11     # end of the A row
        movq    %rdi, %r8               # &B[0][jb]  (jb = 0)
        movq    %r13, %rsi
        shrq    $3, %rsi                # nj / 8
        testq   %rsi, %rsi
        jz      .L1_4

        # ---- 8 element blocks (2 accumulators) -------------------------
        .p2align 4
.L1_8b:
        movq    %rbp, %r10              # restart the A scan for this block
        movq    %r8, %rax               # restart the B scan for this block
        vxorpd  %ymm4, %ymm4, %ymm4     # acc0 = 0
        vxorpd  %ymm5, %ymm5, %ymm5     # acc1 = 0
        .p2align 4
.L1_8k:
        vmovsd  (%r10), %xmm0           # A[i][k]
        vmulsd  %xmm15, %xmm0, %xmm0    # alpha * A[i][k]
        vbroadcastsd %xmm0, %ymm1
        vmovupd (%rax), %ymm2           # B[k][jb .. jb+3]
        vmovupd 32(%rax), %ymm3         # B[k][jb+4 .. jb+7]
        vmulpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm5, %ymm5
        addq    $8, %r10                # k++
        leaq    (%rax,%r13,8), %rax     # B += nj
        cmpq    %r11, %r10
        jne     .L1_8k
        vmovupd %ymm4, (%r9)
        vmovupd %ymm5, 32(%r9)
        addq    $64, %r9
        addq    $64, %r8
        decq    %rsi
        jnz     .L1_8b

        # ---- one 4 element block if needed ----------------------------
.L1_4:
        movq    %r13, %rax
        andq    $7, %rax
        cmpq    $4, %rax
        jb      .L1_s
        movq    %rbp, %r10
        movq    %r8, %rax
        vxorpd  %ymm4, %ymm4, %ymm4
.L1_4k:
        vmovsd  (%r10), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vbroadcastsd %xmm0, %ymm1
        vmovupd (%rax), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    $8, %r10
        leaq    (%rax,%r13,8), %rax
        cmpq    %r11, %r10
        jne     .L1_4k
        vmovupd %ymm4, (%r9)
        addq    $32, %r9
        addq    $32, %r8

        # ---- scalar tail (nj & 3 elements) ----------------------------
.L1_s:
        movq    %r13, %rsi
        andq    $3, %rsi
        testq   %rsi, %rsi
        jz      .L1_iend
        .p2align 4
.L1_sj:
        movq    %rbp, %r10
        movq    %r8, %rax
        vxorpd  %xmm4, %xmm4, %xmm4
.L1_sk:
        vmovsd  (%r10), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0    # alpha * A[i][k]
        vmovsd  (%rax), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2     # * B[k][j]
        vaddsd  %xmm2, %xmm4, %xmm4
        addq    $8, %r10
        leaq    (%rax,%r13,8), %rax
        cmpq    %r11, %r10
        jne     .L1_sk
        vmovsd  %xmm4, (%r9)
        addq    $8, %r9
        addq    $8, %r8
        decq    %rsi
        jnz     .L1_sj

.L1_iend:
        movq    %r11, %rbp              # next A row
        decq    %rcx
        jnz     .Li1

        # ==================================================================
        # pass 2 :  D = beta * D + tmp * C
        #   r9  = &D[i][j] cursor
        #   rbp = &tmp[i][k] row start   r11 = &tmp[i][nj] (row end)
        #   rbx = &C[0][0]               rdi = &C[0][jb] (j-block)
        #   r10 = moving &tmp[i][k]      rax = moving &C[k][jb]
        # ==================================================================
        movq    88(%rsp), %r9           # &D[0][0]
        movq    56(%rsp), %rbp          # &tmp[0][0]
        movq    80(%rsp), %rbx          # &C[0][0]
        movq    %r12, %rcx              # i counter

        .p2align 4
.Li2:
        leaq    (%rbp,%r13,8), %r11     # end of the tmp row
        movq    %rbx, %rdi              # &C[0][jb] (jb = 0)
        movq    %r15, %rsi
        shrq    $3, %rsi                # nl / 8
        testq   %rsi, %rsi
        jz      .L2_4

        # ---- 8 element blocks -----------------------------------------
        .p2align 4
.L2_8b:
        movq    %rbp, %r10              # restart the tmp scan
        movq    %rdi, %rax              # restart the C scan
        vmovupd (%r9), %ymm4
        vmulpd  %ymm13, %ymm4, %ymm4    # beta * D[i][j..]
        vmovupd 32(%r9), %ymm5
        vmulpd  %ymm13, %ymm5, %ymm5
        .p2align 4
.L2_8k:
        vmovsd  (%r10), %xmm0           # tmp[i][k]
        vbroadcastsd %xmm0, %ymm1
        vmovupd (%rax), %ymm2           # C[k][jb .. jb+3]
        vmovupd 32(%rax), %ymm3         # C[k][jb+4 .. jb+7]
        vmulpd  %ymm1, %ymm2, %ymm2
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm5, %ymm5
        addq    $8, %r10                # k++
        leaq    (%rax,%r15,8), %rax     # C += nl
        cmpq    %r11, %r10
        jne     .L2_8k
        vmovupd %ymm4, (%r9)
        vmovupd %ymm5, 32(%r9)
        addq    $64, %r9
        addq    $64, %rdi
        decq    %rsi
        jnz     .L2_8b

        # ---- one 4 element block if needed ----------------------------
.L2_4:
        movq    %r15, %rax
        andq    $7, %rax
        cmpq    $4, %rax
        jb      .L2_s
        movq    %rbp, %r10
        movq    %rdi, %rax
        vmovupd (%r9), %ymm4
        vmulpd  %ymm13, %ymm4, %ymm4
.L2_4k:
        vmovsd  (%r10), %xmm0
        vbroadcastsd %xmm0, %ymm1
        vmovupd (%rax), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    $8, %r10
        leaq    (%rax,%r15,8), %rax
        cmpq    %r11, %r10
        jne     .L2_4k
        vmovupd %ymm4, (%r9)
        addq    $32, %r9
        addq    $32, %rdi

        # ---- scalar tail (nl & 3 elements) ----------------------------
.L2_s:
        movq    %r15, %rsi
        andq    $3, %rsi
        testq   %rsi, %rsi
        jz      .L2_iend
        .p2align 4
.L2_sj:
        movq    %rbp, %r10
        movq    %rdi, %rax
        vmovsd  (%r9), %xmm4
        vmulsd  %xmm13, %xmm4, %xmm4    # beta * D[i][j]
.L2_sk:
        vmovsd  (%r10), %xmm0           # tmp[i][k]
        vmovsd  (%rax), %xmm2           # C[k][j]
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4
        addq    $8, %r10
        leaq    (%rax,%r15,8), %rax
        cmpq    %r11, %r10
        jne     .L2_sk
        vmovsd  %xmm4, (%r9)
        addq    $8, %r9
        addq    $8, %rdi
        decq    %rsi
        jnz     .L2_sj

.L2_iend:
        movq    %r11, %rbp              # next tmp row
        decq    %rcx
        jnz     .Li2

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
