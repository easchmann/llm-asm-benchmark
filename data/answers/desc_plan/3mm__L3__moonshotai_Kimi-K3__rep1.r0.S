# mm3.S -- mm3: G = (A*B) * (C*D) with all matrices row-major double.
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V AMD64:
#   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
#   stack (after push rbp; mov rsp,rbp):
#     A=[rbp+16] B=[rbp+24] F=[rbp+32] C=[rbp+40] D=[rbp+48] G=[rbp+56]
#
# Frame:
#   saved: rbx=[rbp-8] r12=[rbp-16] r13=[rbp-24] r14=[rbp-32] r15=[rbp-40]
#   locals: ni=[rbp-48] nj=[rbp-56] nk=[rbp-64] nl=[rbp-72] nm=[rbp-80]
#           E=[rbp-88]

    .text
    .globl  mm3
    .type   mm3, @function

# -----------------------------------------------------------------------
# Kernel macro:  Z(M x N) = X(M x K) * Y(K x N), row-major doubles.
# The six operands are memory locations holding M, N, K, X, Y, Z.
#
# Register map inside the kernel:
#   rbx = M          r12 = N          r13 = K
#   r14 = Xrow       r15 = Y base     r9  = Zrow
#   r8  = 8*N        rcx = 8*K        r10 = N & ~15
#   rdi = i          rsi = j          rdx = k
#   r11 = running Y pointer           rax = scratch
#   ymm8..ymm11 = accumulators, ymm15 = X[i][k] broadcast, ymm14 = temp
# -----------------------------------------------------------------------
.macro MMKERNEL M_SLOT, N_SLOT, K_SLOT, X_SLOT, Y_SLOT, Z_SLOT
    movq    \M_SLOT, %rbx
    movq    \N_SLOT, %r12
    movq    \K_SLOT, %r13
    movq    \X_SLOT, %r14
    movq    \Y_SLOT, %r15
    movq    \Z_SLOT, %r9
    leaq    (,%r12,8), %r8          # 8*N : Y and Z row stride
    leaq    (,%r13,8), %rcx         # 8*K : X row stride
    movq    %r12, %r10
    andq    $-16, %r10              # N16 = N rounded down to multiple of 16
    xorl    %edi, %edi              # i = 0
0:                                  # ---------- row loop ----------
    xorl    %esi, %esi              # j = 0
    cmpq    %r10, %rsi
    jge     3f                      # no full 16-column block
1:                                  # --- stage 1: 16 columns/pass ---
    vxorpd  %ymm8, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11
    leaq    (%r15,%rsi,8), %r11     # Yp = Y + 8*j
    xorl    %edx, %edx              # k = 0 (K >= 1, do-while)
2:
    vbroadcastsd (%r14,%rdx,8), %ymm15
    vmulpd  (%r11), %ymm15, %ymm14
    vaddpd  %ymm14, %ymm8, %ymm8
    vmulpd  32(%r11), %ymm15, %ymm14
    vaddpd  %ymm14, %ymm9, %ymm9
    vmulpd  64(%r11), %ymm15, %ymm14
    vaddpd  %ymm14, %ymm10, %ymm10
    vmulpd  96(%r11), %ymm15, %ymm14
    vaddpd  %ymm14, %ymm11, %ymm11
    addq    %r8, %r11               # Yp += 8*N
    incq    %rdx
    cmpq    %r13, %rdx
    jl      2b
    vmovupd %ymm8,  (%r9,%rsi,8)
    vmovupd %ymm9,  32(%r9,%rsi,8)
    vmovupd %ymm10, 64(%r9,%rsi,8)
    vmovupd %ymm11, 96(%r9,%rsi,8)
    addq    $16, %rsi
    cmpq    %r10, %rsi
    jl      1b
3:                                  # --- stage 2: 4 columns/pass ---
    leaq    4(%rsi), %rax
    cmpq    %r12, %rax              # j+4 > N ?
    jg      5f
    vxorpd  %ymm8, %ymm8, %ymm8
    leaq    (%r15,%rsi,8), %r11
    xorl    %edx, %edx
4:
    vbroadcastsd (%r14,%rdx,8), %ymm15
    vmulpd  (%r11), %ymm15, %ymm14
    vaddpd  %ymm14, %ymm8, %ymm8
    addq    %r8, %r11
    incq    %rdx
    cmpq    %r13, %rdx
    jl      4b
    vmovupd %ymm8, (%r9,%rsi,8)
    addq    $4, %rsi
    jmp     3b
5:                                  # --- stage 3: scalar tail ---
    cmpq    %r12, %rsi              # j >= N ?
    jge     7f
    vxorpd  %xmm8, %xmm8, %xmm8
    leaq    (%r15,%rsi,8), %r11
    xorl    %edx, %edx
6:
    vmovsd  (%r14,%rdx,8), %xmm15
    vmulsd  (%r11), %xmm15, %xmm14
    vaddsd  %xmm14, %xmm8, %xmm8
    addq    %r8, %r11
    incq    %rdx
    cmpq    %r13, %rdx
    jl      6b
    vmovsd  %xmm8, (%r9,%rsi,8)
    incq    %rsi
    jmp     5b
7:                                  # ---------- end of row ----------
    addq    %rcx, %r14              # Xrow += 8*K
    addq    %r8, %r9                # Zrow += 8*N
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      0b
.endm

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    movq    %rdi, -48(%rbp)         # ni
    movq    %rsi, -56(%rbp)         # nj
    movq    %rdx, -64(%rbp)         # nk
    movq    %rcx, -72(%rbp)         # nl
    movq    %r8,  -80(%rbp)         # nm
    movq    %r9,  -88(%rbp)         # E

    # step 1: E(ni x nj) = A(ni x nk) * B(nk x nj)
    MMKERNEL -48(%rbp), -56(%rbp), -64(%rbp), 16(%rbp), 24(%rbp), -88(%rbp)

    # step 2: F(nj x nl) = C(nj x nm) * D(nm x nl)
    MMKERNEL -56(%rbp), -72(%rbp), -80(%rbp), 40(%rbp), 48(%rbp), 32(%rbp)

    # step 3: G(ni x nl) = E(ni x nj) * F(nj x nl)
    MMKERNEL -48(%rbp), -72(%rbp), -56(%rbp), -88(%rbp), 32(%rbp), 56(%rbp)

    leaq    -40(%rbp), %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper                      # avoid AVX->SSE transition penalty
    popq    %rbp
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
