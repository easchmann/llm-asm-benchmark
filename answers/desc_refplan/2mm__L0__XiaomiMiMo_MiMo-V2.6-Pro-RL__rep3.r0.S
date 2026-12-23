# mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#      double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V x86-64: ni=rdi, nj=rsi, nk=rdx, nl=rcx, alpha=xmm0, beta=xmm1,
# tmp=r8, A=r9, B/C/D on the stack.
#
# Register allocation
#   rbx  : outer index i            rbp : index k (phase 1) / index j (phase 2)
#   rax  : inner column index       r9  : vector limit (nj & ~3, then nl & ~3)
#   r10  : base of B                r11 : base of C
#   r12  : base of D                r13 : walking row pointer for tmp
#   r14  : walking row pointer for A (phase 1), for D (phase 2)
#   r15  : walking row pointer for B (phase 1), for C (phase 2)
#   rdi/rsi/rdx/rcx : ni / nj / nk / nl (kept intact through both phases)

        .text
        .globl mm2
        .type mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # stack args shifted by 6 pushes = 48 bytes
        movq    56(%rsp), %r10          # B
        movq    64(%rsp), %r11          # C
        movq    72(%rsp), %r12          # D

        # ----------------- phase 1: tmp = alpha * A * B -----------------
        movq    %r9, %r14               # row pointer for A
        movq    %r8, %r13               # row pointer for tmp
        movq    %rsi, %r9
        andq    $-4, %r9                # r9 = nj & ~3

        xorq    %rbx, %rbx              # i = 0
.Lp1_i:
        cmpq    %rdi, %rbx
        jge     .Lp1_done

        # tmp row i -> 0
        vxorpd  %ymm2, %ymm2, %ymm2
        xorq    %rax, %rax
.Lzero_vec:
        cmpq    %r9, %rax
        jge     .Lzero_tail
        vmovupd %ymm2, (%r13, %rax, 8)
        addq    $4, %rax
        jmp     .Lzero_vec
.Lzero_tail:
        cmpq    %rsi, %rax
        jge     .Lzero_done
        vmovsd  %xmm2, (%r13, %rax, 8)
        incq    %rax
        jmp     .Lzero_tail
.Lzero_done:

        xorq    %rbp, %rbp              # k = 0
        movq    %r10, %r15              # row pointer for B
.Lp1_k:
        cmpq    %rdx, %rbp
        jge     .Lp1_k_done

        vmovsd  (%r14, %rbp, 8), %xmm2  # A[i][k]
        vmulsd  %xmm0, %xmm2, %xmm2     # s = alpha * A[i][k]
        vbroadcastsd %xmm2, %ymm2

        xorq    %rax, %rax              # j = 0
.Lp1_j_vec:
        cmpq    %r9, %rax
        jge     .Lp1_j_tail
        vmovupd (%r13, %rax, 8), %ymm4  # tmp[i][j..]
        vmovupd (%r15, %rax, 8), %ymm5  # B[k][j..]
        vmulpd  %ymm2, %ymm5, %ymm5     # s * B[k][j..]
        vaddpd  %ymm4, %ymm5, %ymm4
        vmovupd %ymm4, (%r13, %rax, 8)
        addq    $4, %rax
        jmp     .Lp1_j_vec
.Lp1_j_tail:
        cmpq    %rsi, %rax
        jge     .Lp1_j_done
        vmovsd  (%r13, %rax, 8), %xmm4
        vmovsd  (%r15, %rax, 8), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm4
        vmovsd  %xmm4, (%r13, %rax, 8)
        incq    %rax
        jmp     .Lp1_j_tail
.Lp1_j_done:
        incq    %rbp
        leaq    (%r15, %rsi, 8), %r15   # next row of B (stride 8*nj)
        jmp     .Lp1_k
.Lp1_k_done:
        incq    %rbx
        leaq    (%r13, %rsi, 8), %r13   # next row of tmp
        leaq    (%r14, %rdx, 8), %r14   # next row of A  (stride 8*nk)
        jmp     .Lp1_i
.Lp1_done:

        # ----------------- phase 2: D = beta * D + tmp * C -----------------
        movq    %rcx, %r9
        andq    $-4, %r9                # r9 = nl & ~3
        vbroadcastsd %xmm1, %ymm3       # beta broadcast
        movq    %r8, %r13               # row pointer for tmp
        movq    %r12, %r14              # row pointer for D

        xorq    %rbx, %rbx              # i = 0
.Lp2_i:
        cmpq    %rdi, %rbx
        jge     .Lp2_done

        # D row i *= beta
        xorq    %rax, %rax
.Lscale_vec:
        cmpq    %r9, %rax
        jge     .Lscale_tail
        vmovupd (%r14, %rax, 8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r14, %rax, 8)
        addq    $4, %rax
        jmp     .Lscale_vec
.Lscale_tail:
        cmpq    %rcx, %rax
        jge     .Lscale_done
        vmovsd  (%r14, %rax, 8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14, %rax, 8)
        incq    %rax
        jmp     .Lscale_tail
.Lscale_done:

        movq    %r11, %r15              # row pointer for C
        xorq    %rbp, %rbp              # j = 0
.Lp2_k:
        cmpq    %rsi, %rbp
        jge     .Lp2_k_done

        vmovsd  (%r13, %rbp, 8), %xmm2  # tmp[i][j]
        vbroadcastsd %xmm2, %ymm2

        xorq    %rax, %rax              # l = 0
.Lp2_l_vec:
        cmpq    %r9, %rax
        jge     .Lp2_l_tail
        vmovupd (%r14, %rax, 8), %ymm4  # D[i][l..]
        vmovupd (%r15, %rax, 8), %ymm5  # C[j][l..]
        vmulpd  %ymm2, %ymm5, %ymm5     # tmp[i][j] * C[j][l..]
        vaddpd  %ymm4, %ymm5, %ymm4
        vmovupd %ymm4, (%r14, %rax, 8)
        addq    $4, %rax
        jmp     .Lp2_l_vec
.Lp2_l_tail:
        cmpq    %rcx, %rax
        jge     .Lp2_l_done
        vmovsd  (%r14, %rax, 8), %xmm4
        vmovsd  (%r15, %rax, 8), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm4
        vmovsd  %xmm4, (%r14, %rax, 8)
        incq    %rax
        jmp     .Lp2_l_tail
.Lp2_l_done:
        incq    %rbp
        leaq    (%r15, %rcx, 8), %r15   # next row of C (stride 8*nl)
        jmp     .Lp2_k
.Lp2_k_done:
        incq    %rbx
        leaq    (%r13, %rsi, 8), %r13   # next row of tmp
        leaq    (%r14, %rcx, 8), %r14   # next row of D  (stride 8*nl)
        jmp     .Lp2_i
.Lp2_done:

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size mm2, .-mm2
