# mm2.S — x86-64 implementation of the PolyBench-style mm2 kernel
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V AMD64 calling convention:
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  xmm0=alpha  xmm1=beta
#   r8=tmp  r9=A    [rsp+8]=B  [rsp+16]=C  [rsp+24]=D  (at entry)

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # after 6 pushes (48 bytes): B=56(%rsp), C=64(%rsp), D=72(%rsp)

    movq    %rdi, %r12              # r12 = ni
    movq    %rsi, %r13              # r13 = nj
    movq    %rdx, %r14              # r14 = nk
    movq    %rcx, %r15              # r15 = nl
    movq    %r8,  %rbx              # rbx = tmp
    movq    56(%rsp), %rbp          # rbp = B
    # r9 keeps A for phase 1

# ======================================================================
# Phase 1: tmp = alpha * A * B      (tmp is ni x nj)
#   Loop structure: for i, tile j (16/4/1), accumulate over k.
#   Accumulators live in ymm registers across the full k loop.
# ======================================================================
    xorq    %r10, %r10              # i = 0
.L1_i:
    cmpq    %r12, %r10
    jge     .L1_done
    movq    %r10, %rax
    imulq   %r14, %rax
    leaq    (%r9,%rax,8), %rdi      # rdi = &A[i*nk]
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%rbx,%rax,8), %rsi     # rsi = &tmp[i*nj]
    xorq    %r11, %r11              # j = 0
.L1_j:
    movq    %r13, %rax
    subq    %r11, %rax              # rax = remaining columns
    cmpq    $16, %rax
    jl      .L1_j4

    # ---- 16-wide j tile ----
    vxorpd  %ymm8, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11
    leaq    (%rbp,%r11,8), %rcx     # rcx = &B[0*nj + j]
    xorq    %rdx, %rdx              # k = 0
.L1_k16:
    vmovsd  (%rdi,%rdx,8), %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12   # s = alpha * A[i][k]
    vbroadcastsd %xmm12, %ymm12
    vmovupd (%rcx), %ymm13
    vmulpd  %ymm12, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm8, %ymm8
    vmovupd 32(%rcx), %ymm13
    vmulpd  %ymm12, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm9, %ymm9
    vmovupd 64(%rcx), %ymm13
    vmulpd  %ymm12, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm10, %ymm10
    vmovupd 96(%rcx), %ymm13
    vmulpd  %ymm12, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm11, %ymm11
    movq    %r13, %rax
    leaq    (%rcx,%rax,8), %rcx     # rcx += nj*8 (next B row)
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .L1_k16
    vmovupd %ymm8,  (%rsi,%r11,8)
    vmovupd %ymm9,  32(%rsi,%r11,8)
    vmovupd %ymm10, 64(%rsi,%r11,8)
    vmovupd %ymm11, 96(%rsi,%r11,8)
    addq    $16, %r11
    jmp     .L1_j

.L1_j4:
    cmpq    $4, %rax
    jl      .L1_j1
    # ---- 4-wide j tile ----
    vxorpd  %ymm8, %ymm8, %ymm8
    leaq    (%rbp,%r11,8), %rcx
    xorq    %rdx, %rdx
.L1_k4:
    vmovsd  (%rdi,%rdx,8), %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12
    vbroadcastsd %xmm12, %ymm12
    vmovupd (%rcx), %ymm13
    vmulpd  %ymm12, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm8, %ymm8
    movq    %r13, %rax
    leaq    (%rcx,%rax,8), %rcx
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .L1_k4
    vmovupd %ymm8, (%rsi,%r11,8)
    addq    $4, %r11
    movq    %r13, %rax
    subq    %r11, %rax
    jmp     .L1_j4

.L1_j1:
    cmpq    %r13, %r11
    jge     .L1_jdone
    # ---- scalar j tail ----
    vxorpd  %xmm8, %xmm8, %xmm8     # sum = 0
    leaq    (%rbp,%r11,8), %rcx
    xorq    %rdx, %rdx
.L1_k1:
    vmovsd  (%rdi,%rdx,8), %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12   # alpha * A[i][k]
    vmovsd  (%rcx), %xmm13
    vmulsd  %xmm12, %xmm13, %xmm13  # * B[k][j]
    vaddsd  %xmm13, %xmm8, %xmm8
    movq    %r13, %rax
    leaq    (%rcx,%rax,8), %rcx
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .L1_k1
    vmovsd  %xmm8, (%rsi,%r11,8)
    incq    %r11
    jmp     .L1_j1

.L1_jdone:
    incq    %r10
    jmp     .L1_i
.L1_done:

# ======================================================================
# Phase 2: D = beta * D + tmp * C   (D is ni x nl, C is nj x nl)
# ======================================================================
    movq    64(%rsp), %rbp          # rbp = C
    movq    72(%rsp), %r9           # r9  = D
    vbroadcastsd %xmm1, %ymm15      # ymm15 = beta (x4)

    xorq    %r10, %r10              # i = 0
.L2_i:
    cmpq    %r12, %r10
    jge     .Lall_done
    movq    %r10, %rax
    imulq   %r15, %rax
    leaq    (%r9,%rax,8), %rsi      # rsi = &D[i*nl]
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%rbx,%rax,8), %rdi     # rdi = &tmp[i*nj]
    xorq    %r11, %r11              # j = 0
.L2_j:
    movq    %r15, %rax
    subq    %r11, %rax              # remaining columns
    cmpq    $16, %rax
    jl      .L2_j4

    # ---- 16-wide j tile ----
    vmovupd (%rsi,%r11,8), %ymm8
    vmulpd  %ymm15, %ymm8, %ymm8    # acc = beta * D[i][j..]
    vmovupd 32(%rsi,%r11,8), %ymm9
    vmulpd  %ymm15, %ymm9, %ymm9
    vmovupd 64(%rsi,%r11,8), %ymm10
    vmulpd  %ymm15, %ymm10, %ymm10
    vmovupd 96(%rsi,%r11,8), %ymm11
    vmulpd  %ymm15, %ymm11, %ymm11
    leaq    (%rbp,%r11,8), %rcx     # rcx = &C[0*nl + j]
    xorq    %rdx, %rdx              # k = 0
.L2_k16:
    vmovsd  (%rdi,%rdx,8), %xmm12   # s = tmp[i][k]
    vbroadcastsd %xmm12, %ymm12
    vmovupd (%rcx), %ymm13
    vmulpd  %ymm12, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm8, %ymm8
    vmovupd 32(%rcx), %ymm13
    vmulpd  %ymm12, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm9, %ymm9
    vmovupd 64(%rcx), %ymm13
    vmulpd  %ymm12, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm10, %ymm10
    vmovupd 96(%rcx), %ymm13
    vmulpd  %ymm12, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm11, %ymm11
    movq    %r15, %rax
    leaq    (%rcx,%rax,8), %rcx     # rcx += nl*8 (next C row)
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L2_k16
    vmovupd %ymm8,  (%rsi,%r11,8)
    vmovupd %ymm9,  32(%rsi,%r11,8)
    vmovupd %ymm10, 64(%rsi,%r11,8)
    vmovupd %ymm11, 96(%rsi,%r11,8)
    addq    $16, %r11
    jmp     .L2_j

.L2_j4:
    cmpq    $4, %rax
    jl      .L2_j1
    # ---- 4-wide j tile ----
    vmovupd (%rsi,%r11,8), %ymm8
    vmulpd  %ymm15, %ymm8, %ymm8
    leaq    (%rbp,%r11,8), %rcx
    xorq    %rdx, %rdx
.L2_k4:
    vmovsd  (%rdi,%rdx,8), %xmm12
    vbroadcastsd %xmm12, %ymm12
    vmovupd (%rcx), %ymm13
    vmulpd  %ymm12, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm8, %ymm8
    movq    %r15, %rax
    leaq    (%rcx,%rax,8), %rcx
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L2_k4
    vmovupd %ymm8, (%rsi,%r11,8)
    addq    $4, %r11
    movq    %r15, %rax
    subq    %r11, %rax
    jmp     .L2_j4

.L2_j1:
    cmpq    %r15, %r11
    jge     .L2_jdone
    # ---- scalar j tail ----
    vmovsd  (%rsi,%r11,8), %xmm8
    vmulsd  %xmm1, %xmm8, %xmm8     # acc = beta * D[i][j]
    leaq    (%rbp,%r11,8), %rcx
    xorq    %rdx, %rdx
.L2_k1:
    vmovsd  (%rdi,%rdx,8), %xmm12   # tmp[i][k]
    vmovsd  (%rcx), %xmm13
    vmulsd  %xmm12, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm8, %xmm8
    movq    %r15, %rax
    leaq    (%rcx,%rax,8), %rcx
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L2_k1
    vmovsd  %xmm8, (%rsi,%r11,8)
    incq    %r11
    jmp     .L2_j1

.L2_jdone:
    incq    %r10
    jmp     .L2_i

.Lall_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
