# mm2: void mm2(long ni, long nj, long nk, long nl,
#               double alpha, double beta,
#               double *tmp, const double *A, const double *B,
#               const double *C, double *D)
#
# System V AMD64 argument locations at entry:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = tmp, r9 = A
#   [rsp+8] = B, [rsp+16] = C, [rsp+24] = D
#   xmm0 = alpha, xmm1 = beta
#
# After pushing 6 callee-saved registers (48 bytes):
#   [rsp+56] = B, [rsp+64] = C, [rsp+72] = D

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # persist arguments in callee-saved registers
        movq    %rdi, %rbx              # rbx = ni
        movq    %rsi, %rbp              # rbp = nj
        movq    %rdx, %r12              # r12 = nk
        movq    %rcx, %r13              # r13 = nl
        movq    %r8,  %r14              # r14 = tmp
        movq    %r9,  %r15              # r15 = A

        # vector/scalar copies of alpha and beta (AVX2 register broadcast)
        vbroadcastsd %xmm0, %ymm13      # ymm13 = alpha x4; xmm13 = alpha
        vbroadcastsd %xmm1, %ymm14      # ymm14 = beta  x4; xmm14 = beta

# ----------------------------------------------------------------------
# Loop nest 1: tmp[i,j] = sum_k alpha * A[i,k] * B[k,j]
#   r11 = 8*nj (B / tmp row stride), rax = 8*nk (A row stride)
# ----------------------------------------------------------------------
        movq    %rbp, %r11
        shlq    $3, %r11                # r11 = 8*nj
        movq    %r12, %rax
        shlq    $3, %rax                # rax = 8*nk

        xorl    %edi, %edi              # i = 0
        movq    %r15, %r8               # r8  = Arow  = &A[0,0]
        movq    %r14, %r9               # r9  = Trow  = &tmp[0,0]
        testq   %rbx, %rbx
        jle     .L1_done

.L1_i_loop:
        xorl    %esi, %esi              # j = 0

.L1_jvec:                               # while (j + 4 <= nj)
        leaq    4(%rsi), %rcx
        cmpq    %rbp, %rcx
        jg      .L1_jtail_chk

        vxorpd  %ymm0, %ymm0, %ymm0     # acc = 0.0
        movq    56(%rsp), %r10          # B
        leaq    (%r10,%rsi,8), %r10     # Brow = &B[0,j]
        xorl    %edx, %edx              # k = 0
        testq   %r12, %r12
        jle     .L1_kvec_done

.L1_kvec:                               # for k in 0..nk-1
        vbroadcastsd (%r8,%rdx,8), %ymm1    # A[i,k] x4
        vmulpd  %ymm13, %ymm1, %ymm1        # alpha * A[i,k]
        vmulpd  (%r10), %ymm1, %ymm2        # *(B[k, j..j+3])
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    %r11, %r10                  # Brow += 8*nj
        incq    %rdx
        cmpq    %r12, %rdx
        jl      .L1_kvec

.L1_kvec_done:
        vmovupd %ymm0, (%r9,%rsi,8)     # tmp[i, j..j+3] = acc
        movq    %rcx, %rsi              # j += 4
        jmp     .L1_jvec

.L1_jtail_chk:
        cmpq    %rbp, %rsi
        jge     .L1_jtail_done

.L1_jtail:                              # scalar columns j..nj-1
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    56(%rsp), %r10          # B
        leaq    (%r10,%rsi,8), %r10     # Brow = &B[0,j]
        xorl    %edx, %edx
        testq   %r12, %r12
        jle     .L1_ktail_store

.L1_ktail:
        vmovsd  (%r8,%rdx,8), %xmm1     # A[i,k]
        vmulsd  %xmm13, %xmm1, %xmm1    # alpha * A[i,k]
        vmulsd  (%r10), %xmm1, %xmm2    # * B[k,j]
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    %r11, %r10
        incq    %rdx
        cmpq    %r12, %rdx
        jl      .L1_ktail

.L1_ktail_store:
        vmovsd  %xmm0, (%r9,%rsi,8)     # tmp[i,j] = acc
        incq    %rsi
        cmpq    %rbp, %rsi
        jl      .L1_jtail

.L1_jtail_done:
        addq    %rax, %r8               # Arow += 8*nk
        addq    %r11, %r9               # Trow += 8*nj
        incq    %rdi
        cmpq    %rbx, %rdi
        jl      .L1_i_loop

.L1_done:

# ----------------------------------------------------------------------
# Loop nest 2: D[i,j] = beta * D[i,j] + sum_k tmp[i,k] * C[k,j]
#   r11 = 8*nl (C / D row stride), rax = 8*nj (tmp row stride)
# ----------------------------------------------------------------------
        movq    %r13, %r11
        shlq    $3, %r11                # r11 = 8*nl
        movq    %rbp, %rax
        shlq    $3, %rax                # rax = 8*nj

        xorl    %edi, %edi              # i = 0
        movq    %r14, %r8               # r8 = Trow = &tmp[0,0]
        movq    72(%rsp), %r9           # r9 = Drow = &D[0,0]
        testq   %rbx, %rbx
        jle     .L2_done

.L2_i_loop:
        xorl    %esi, %esi              # j = 0

.L2_jvec:                               # while (j + 4 <= nl)
        leaq    4(%rsi), %rcx
        cmpq    %r13, %rcx
        jg      .L2_jtail_chk

        vmovupd (%r9,%rsi,8), %ymm0     # acc = D[i, j..j+3]
        vmulpd  %ymm14, %ymm0, %ymm0    # acc *= beta
        movq    64(%rsp), %r10          # C
        leaq    (%r10,%rsi,8), %r10     # Crow = &C[0,j]
        xorl    %edx, %edx              # k = 0
        testq   %rbp, %rbp
        jle     .L2_kvec_done

.L2_kvec:                               # for k in 0..nj-1
        vbroadcastsd (%r8,%rdx,8), %ymm1    # tmp[i,k] x4
        vmulpd  (%r10), %ymm1, %ymm2        # * C[k, j..j+3]
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    %r11, %r10                  # Crow += 8*nl
        incq    %rdx
        cmpq    %rbp, %rdx
        jl      .L2_kvec

.L2_kvec_done:
        vmovupd %ymm0, (%r9,%rsi,8)     # D[i, j..j+3] = acc
        movq    %rcx, %rsi              # j += 4
        jmp     .L2_jvec

.L2_jtail_chk:
        cmpq    %r13, %rsi
        jge     .L2_jtail_done

.L2_jtail:                              # scalar columns j..nl-1
        vmovsd  (%r9,%rsi,8), %xmm0     # acc = D[i,j]
        vmulsd  %xmm14, %xmm0, %xmm0    # acc *= beta
        movq    64(%rsp), %r10          # C
        leaq    (%r10,%rsi,8), %r10     # Crow = &C[0,j]
        xorl    %edx, %edx
        testq   %rbp, %rbp
        jle     .L2_ktail_store

.L2_ktail:
        vmovsd  (%r8,%rdx,8), %xmm1     # tmp[i,k]
        vmulsd  (%r10), %xmm1, %xmm2    # * C[k,j]
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    %r11, %r10
        incq    %rdx
        cmpq    %rbp, %rdx
        jl      .L2_ktail

.L2_ktail_store:
        vmovsd  %xmm0, (%r9,%rsi,8)     # D[i,j] = acc
        incq    %rsi
        cmpq    %r13, %rsi
        jl      .L2_jtail

.L2_jtail_done:
        addq    %rax, %r8               # Trow += 8*nj
        addq    %r11, %r9               # Drow += 8*nl
        incq    %rdi
        cmpq    %rbx, %rdi
        jl      .L2_i_loop

.L2_done:

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2
