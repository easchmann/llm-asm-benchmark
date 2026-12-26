# mm2 — tmp = alpha * (A * B);  D = beta * D + tmp * C
# x86-64, System V ABI, GNU assembler (AT&T), AVX/AVX2 only (no AVX-512), no calls.
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D);
#
# Args: rdi=ni  rsi=nj  rdx=nk  rcx=nl  xmm0=alpha  xmm1=beta
#       r8=tmp  r9=A    16(%rbp)=B  24(%rbp)=C  32(%rbp)=D
#
# Row-major layout: element (i,j) of a matrix with c columns is at i*c + j.

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        # ---------------- prologue ----------------
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp                # spill area: -48(%rbp) = alpha, -56(%rbp) = beta

        vmovsd  %xmm0, -48(%rbp)         # spill alpha
        vmovsd  %xmm1, -56(%rbp)         # spill beta

        movq    %rdi, %r12               # ni
        movq    %rsi, %r13               # nj
        movq    %rdx, %r14               # nk
        movq    %rcx, %r15               # nl
        movq    %r8, %rdi                # tmp (base kept for both passes)
        movq    %r9, %rbx                # A

        # =============== pass 1: tmp = alpha * A * B ===============
        vbroadcastsd -48(%rbp), %ymm8    # alpha in all 4 lanes
        vxorpd  %ymm10, %ymm10, %ymm10   # +0.0 in all lanes

        movq    %rbx, %r8                # &A[i][0]
        movq    %rdi, %r9                # &tmp[i][0]
        movq    %r12, %rax               # i counter
L1_i:
        testq   %rax, %rax
        jz      L1_done

        # ---- tmp[i][*] = 0.0 ----
        movq    %r9, %rsi
        movq    %r13, %rdx               # count = nj
L1_clr:
        cmpq    $4, %rdx
        jb      L1_clr_tail
        vmovupd %ymm10, (%rsi)
        addq    $32, %rsi
        subq    $4, %rdx
        jmp     L1_clr
L1_clr_tail:
        testq   %rdx, %rdx
        jz      L1_clr_end
        vmovsd  %xmm10, (%rsi)
        addq    $8, %rsi
        decq    %rdx
        jmp     L1_clr_tail
L1_clr_end:

        xorq    %rcx, %rcx               # k = 0
        movq    16(%rbp), %r10           # &B[0][0]
L1_k:
        cmpq    %r14, %rcx
        jae     L1_k_end

        vbroadcastsd (%r8, %rcx, 8), %ymm0   # A[i][k]
        vmulpd  %ymm8, %ymm0, %ymm0          # alpha * A[i][k]

        movq    %r10, %r11               # &B[k][0]
        movq    %r9, %rsi                # &tmp[i][0]
        movq    %r13, %rdx               # nj elements
L1_j:
        cmpq    $4, %rdx
        jb      L1_j_tail
        vmovupd (%r11), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%rsi), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %r11
        addq    $32, %rsi
        subq    $4, %rdx
        jmp     L1_j
L1_j_tail:
        testq   %rdx, %rdx
        jz      L1_j_end
        vmovsd  (%r11), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%rsi), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %r11
        addq    $8, %rsi
        decq    %rdx
        jmp     L1_j_tail
L1_j_end:

        leaq    (%r10, %r13, 8), %r10    # &B[k+1][0]
        incq    %rcx
        jmp     L1_k
L1_k_end:

        leaq    (%r8, %r14, 8), %r8      # &A[i+1][0]
        leaq    (%r9, %r13, 8), %r9      # &tmp[i+1][0]
        decq    %rax
        jmp     L1_i
L1_done:

        # =============== pass 2: D = beta * D + tmp * C ===============
        vbroadcastsd -56(%rbp), %ymm9    # beta in all 4 lanes

        movq    %rdi, %r9                # &tmp[i][0]
        movq    32(%rbp), %r8            # &D[i][0]
        movq    24(%rbp), %rsi           # base of C
        movq    %r12, %rax               # i counter
L2_i:
        testq   %rax, %rax
        jz      L2_done

        # ---- D[i][*] *= beta ----
        movq    %r8, %r11
        movq    %r15, %rdx               # count = nl
L2_scale:
        cmpq    $4, %rdx
        jb      L2_scale_tail
        vmovupd (%r11), %ymm1
        vmulpd  %ymm9, %ymm1, %ymm1
        vmovupd %ymm1, (%r11)
        addq    $32, %r11
        subq    $4, %rdx
        jmp     L2_scale
L2_scale_tail:
        testq   %rdx, %rdx
        jz      L2_scale_end
        vmovsd  (%r11), %xmm1
        vmulsd  %xmm9, %xmm1, %xmm1
        vmovsd  %xmm1, (%r11)
        addq    $8, %r11
        decq    %rdx
        jmp     L2_scale_tail
L2_scale_end:

        xorq    %rcx, %rcx               # k = 0
        movq    %rsi, %r10               # &C[0][0]
L2_k:
        cmpq    %r13, %rcx
        jae     L2_k_end

        vbroadcastsd (%r9, %rcx, 8), %ymm0   # tmp[i][k]

        movq    %r10, %r11               # &C[k][0]
        movq    %r8, %rdx                # &D[i][0]
        movq    %r15, %rbx               # nl elements
L2_j:
        cmpq    $4, %rbx
        jb      L2_j_tail
        vmovupd (%r11), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%rdx), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rdx)
        addq    $32, %r11
        addq    $32, %rdx
        subq    $4, %rbx
        jmp     L2_j
L2_j_tail:
        testq   %rbx, %rbx
        jz      L2_j_end
        vmovsd  (%r11), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%rdx), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)
        addq    $8, %r11
        addq    $8, %rdx
        decq    %rbx
        jmp     L2_j_tail
L2_j_end:

        leaq    (%r10, %r15, 8), %r10    # &C[k+1][0]
        incq    %rcx
        jmp     L2_k
L2_k_end:

        leaq    (%r8, %r15, 8), %r8      # &D[i+1][0]
        leaq    (%r9, %r13, 8), %r9      # &tmp[i+1][0]
        decq    %rax
        jmp     L2_i
L2_done:

        # ---------------- epilogue ----------------
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
