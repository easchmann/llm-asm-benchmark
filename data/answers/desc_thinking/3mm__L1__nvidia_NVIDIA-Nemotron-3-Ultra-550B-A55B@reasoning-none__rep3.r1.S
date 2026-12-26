.text
.globl mm3
.type mm3, @function
mm3:
    # ------------------------------------------------------------
    # Function prologue
    # ------------------------------------------------------------
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # ------------------------------------------------------------
    # Argument map (System V AMD64 ABI)
    # ------------------------------------------------------------
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8  = nm
    # r9  = *E
    # Stack (16‑byte aligned after pushes):
    #   8(%rbp)  = *A
    #   16(%rbp) = *B
    #   24(%rbp) = *F
    #   32(%rbp) = *C
    #   40(%rbp) = *D
    #   48(%rbp) = *G
    # ------------------------------------------------------------
    movq    8(%rbp),  %r10    # A
    movq    16(%rbp), %r11    # B
    movq    24(%rbp), %r12    # F   (scratch / output of 2nd GEMM)
    movq    32(%rbp), %r13    # C
    movq    40(%rbp), %r14    # D
    movq    48(%rbp), %r15    # G

    # ------------------------------------------------------------
    # 1) E = A * B          (ni × nk) * (nk × nj) -> (ni × nj)
    # ------------------------------------------------------------
    movq    %rdi, %rax        # ni
    movq    %rsi, %rbx        # nj
    movq    %rdx, %rcx        # nk
    movq    %r9,  %rdx        # E
    call    gemm_kernel

    # ------------------------------------------------------------
    # 2) F = C * D          (nj × nm) * (nm × nl) -> (nj × nl)
    # ------------------------------------------------------------
    movq    %rsi, %rax        # ni = nj
    movq    %rcx, %rbx        # nj = nl   (rcx still = nl from arg4)
    movq    %r8,  %rcx        # nk = nm
    movq    %r12, %rdx        # F
    movq    %r13, %r10        # C
    movq    %r14, %r11        # D
    call    gemm_kernel

    # ------------------------------------------------------------
    # 3) G = E * F          (ni × nj) * (nj × nl) -> (ni × nl)
    # ------------------------------------------------------------
    movq    %rdi, %rax        # ni
    movq    %rcx, %rbx        # nj = nl (rcx = nl)
    movq    %rsi, %rcx        # nk = nj
    movq    %r15, %rdx        # G
    movq    %r9,  %r10        # E
    movq    %r12, %r11        # F
    call    gemm_kernel

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# ============================================================
# gemm_kernel
# Input (registers):
#   rax = M (rows of A / C)
#   rbx = N (cols of B / C)
#   rcx = K (cols of A / rows of B)
#   rdx = C (output matrix, M × N, row‑major, ldc = N)
#   r10 = A (M × K, row‑major, lda = K)
#   r11 = B (K × N, row‑major, ldb = N)
# All dimensions >= 1.
# Clobbers: all caller‑saved registers, YMM0‑YMM15.
# ============================================================
.type gemm_kernel, @function
gemm_kernel:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rax, %r12        # M
    movq    %rbx, %r13        # N
    movq    %rcx, %r14        # K
    movq    %rdx, %r15        # C
    movq    %r10, %rbx        # A
    movq    %r11, %rbp        # B

    # --------------------------------------------------------
    # Outer loop over M (rows of A / C)
    # --------------------------------------------------------
    xorq    %rax, %rax        # i = 0
.L_m_loop:
    cmpq    %r12, %rax
    jge     .L_m_done

    # --------------------------------------------------------
    # Inner loop over N in chunks of 4 (columns of B / C)
    # --------------------------------------------------------
    xorq    %rcx, %rcx        # j = 0
.L_n_loop:
    cmpq    %r13, %rcx
    jge     .L_n_done

    # Load 4 accumulators = 0
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Pointers for this tile
    leaq    (%rbx,%rax,8), %rsi        # A[i*K]
    leaq    (%rbp,%rcx,8), %rdi        # B + j
    leaq    (%r15,%rax,8), %r8         # C[i*N]
    leaq    (%r8,%rcx,8), %r9          # &C[i][j]

    # Pre-compute row strides for B (N * 8 bytes)
    leaq    (%r13,%r13,1), %r10        # r10 = 2*N
    leaq    (%r13,%r10,1), %r11        # r11 = 3*N

    # ----------------------------------------------------
    # K-loop (unrolled by 2)
    # ----------------------------------------------------
    xorq    %rdx, %rdx        # k = 0
.L_k_loop:
    cmpq    %r14, %rdx
    jge     .L_k_done

    # Load 2 elements from A row (broadcast to 4 lanes)
    vmovsd  (%rsi,%rdx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmovsd  8(%rsi,%rdx,8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    # Load 4 elements from each of 4 rows of B (total 4 vectors)
    vmovupd (%rdi,%rdx,8), %ymm6
    vmovupd (%rdi,%rdx,8), %ymm7
    addq    $8, %rdi
    vmovupd (%rdi,%rdx,8), %ymm8
    vmovupd (%rdi,%rdx,8), %ymm9
    subq    $8, %rdi

    # FMA
    vfmadd231pd %ymm4, %ymm6, %ymm0
    vfmadd231pd %ymm4, %ymm7, %ymm1
    vfmadd231pd %ymm4, %ymm8, %ymm2
    vfmadd231pd %ymm4, %ymm9, %ymm3

    addq    $2, %rdx
    jmp     .L_k_loop
.L_k_done:

    # Horizontal reduction of ymm0..3 if K was odd
    testq   $1, %r14
    jz      .L_store
    # K odd: one extra iteration
    vmovsd  (%rsi,%r14,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmovupd (%rdi,%r14,8), %ymm6
    vfmadd231pd %ymm4, %ymm6, %ymm0
    vmovupd (%rdi,%r14,8), %ymm7
    vfmadd231pd %ymm4, %ymm7, %ymm1
    vmovupd (%rdi,%r14,8), %ymm8
    vfmadd231pd %ymm4, %ymm8, %ymm2
    vmovupd (%rdi,%r14,8), %ymm9
    vfmadd231pd %ymm4, %ymm9, %ymm3

.L_store:
    # Store 4 results
    vmovupd %ymm0, (%r9)
    vmovupd %ymm1, (%r9,%r13,8)
    vmovupd %ymm2, (%r9,%r10,8)
    vmovupd %ymm3, (%r9,%r11,8)

    addq    $4, %rcx
    jmp     .L_n_loop
.L_n_done:

    incq    %rax
    jmp     .L_m_loop
.L_m_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
.size gemm_kernel, .-gemm_kernel
