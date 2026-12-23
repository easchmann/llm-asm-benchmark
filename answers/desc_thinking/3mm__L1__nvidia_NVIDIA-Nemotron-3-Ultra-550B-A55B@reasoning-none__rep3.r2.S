.text
.globl mm3
.type mm3, @function
mm3:
    # ------------------------------------------------------------
    # Function prologue (save callee-saved registers)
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
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=*E
    # Stack (16-byte aligned after 6 pushes):
    #   8(%rbp)  = *A
    #   16(%rbp) = *B
    #   24(%rbp) = *F
    #   32(%rbp) = *C
    #   40(%rbp) = *D
    #   48(%rbp) = *G
    # ------------------------------------------------------------
    movq    8(%rbp),  %r10    # A
    movq    16(%rbp), %r11    # B
    movq    24(%rbp), %r12    # F (scratch / output of 2nd GEMM)
    movq    32(%rbp), %r13    # C
    movq    40(%rbp), %r14    # D
    movq    48(%rbp), %r15    # G

    # ------------------------------------------------------------
    # 1) E = A * B          (ni x nk) * (nk x nj) -> (ni x nj)
    # ------------------------------------------------------------
    movq    %rdi, %rax        # M = ni
    movq    %rsi, %rbx        # N = nj
    movq    %rdx, %rcx        # K = nk
    movq    %r9,  %rdx        # C = E
    call    gemm_kernel

    # ------------------------------------------------------------
    # 2) F = C * D          (nj x nm) * (nm x nl) -> (nj x nl)
    # ------------------------------------------------------------
    movq    %rsi, %rax        # M = nj
    movq    %rcx, %rbx        # N = nl (rcx still = nl from arg4)
    movq    %r8,  %rcx        # K = nm
    movq    %r12, %rdx        # C = F
    movq    %r13, %r10        # A = C
    movq    %r14, %r11        # B = D
    call    gemm_kernel

    # ------------------------------------------------------------
    # 3) G = E * F          (ni x nj) * (nj x nl) -> (ni x nl)
    # ------------------------------------------------------------
    movq    %rdi, %rax        # M = ni
    movq    %rcx, %rbx        # N = nl (rcx = nl)
    movq    %rsi, %rcx        # K = nj
    movq    %r15, %rdx        # C = G
    movq    %r9,  %r10        # A = E
    movq    %r12, %r11        # B = F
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
# gemm_kernel: C += A * B   (C is MxN, A is MxK, B is KxN)
# Input registers (System V calling convention):
#   %rax = M (rows of A and C)
#   %rbx = N (cols of B and C)
#   %rcx = K (cols of A / rows of B)
#   %rdx = pointer to C (row-major, leading dimension N)
#   %r10 = pointer to A (row-major, leading dimension K)
#   %r11 = pointer to B (row-major, leading dimension N)
# All dimensions >= 1.
# Clobbers: all caller-saved registers, YMM0-YMM15.
# ============================================================
.type gemm_kernel, @function
gemm_kernel:
    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Copy arguments to callee-saved registers
    movq    %rax, %r12        # M
    movq    %rbx, %r13        # N
    movq    %rcx, %r14        # K
    movq    %rdx, %r15        # C
    movq    %r10, %rbx        # A
    movq    %r11, %rbp        # B

    # Precompute N*8 (row stride in bytes for B and C)
    leaq    (%r13,%r13,1), %r10        # 2*N
    leaq    (%r13,%r10,1), %r11        # 3*N
    shlq    $3, %r10                   # 16*N
    shlq    $3, %r11                   # 24*N
    movq    %r13, %rax
    shlq    $3, %rax                   # 8*N (row stride)
    movq    %rax, 8(%rsp)              # spill row_stride to stack slot

    # --------------------------------------------------------
    # Outer loop over M (rows of A / C)
    # --------------------------------------------------------
    xorq    %rax, %rax                # i = 0
.L_m_loop:
    cmpq    %r12, %rax
    jge     .L_m_done

    # Base pointers for current row of A and C
    leaq    (%rbx,%rax,8), %rsi       # A + i*K
    leaq    (%r15,%rax,8), %r8        # C + i*N

    # --------------------------------------------------------
    # Inner loop over N in chunks of 4 columns
    # --------------------------------------------------------
    xorq    %rcx, %rcx                # j = 0
.L_n_loop:
    cmpq    %r13, %rcx
    jge     .L_n_done

    # Zero 4 accumulators (each holds 4 doubles)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Pointer to B column j (start of 4 rows)
    leaq    (%rbp,%rcx,8), %rdi       # B + j
    # Pointer to C[i][j]
    leaq    (%r8,%rcx,8), %r9         # &C[i][j]

    # ----------------------------------------------------
    # K-loop (unrolled by 2)
    # ----------------------------------------------------
    xorq    %rdx, %rdx                # k = 0
.L_k_loop:
    cmpq    %r14, %rdx
    jge     .L_k_done

    # Load 2 elements from A row, broadcast to 4 lanes
    vmovsd  (%rsi,%rdx,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmovsd  8(%rsi,%rdx,8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    # Load 4 elements from each of 4 consecutive rows of B
    # Row 0
    vmovupd (%rdi,%rdx,8), %ymm6
    # Row 1
    vmovupd (%rdi,%rdx,8), %ymm7
    addq    $8, %rdi
    # Row 2
    vmovupd (%rdi,%rdx,8), %ymm8
    # Row 3
    vmovupd (%rdi,%rdx,8), %ymm9
    subq    $8, %rdi

    # FMA: acc += a * b
    vfmadd231pd %ymm4, %ymm6, %ymm0
    vfmadd231pd %ymm4, %ymm7, %ymm1
    vfmadd231pd %ymm4, %ymm8, %ymm2
    vfmadd231pd %ymm4, %ymm9, %ymm3

    addq    $2, %rdx
    jmp     .L_k_loop
.L_k_done:

    # Handle odd K (one extra iteration)
    testq   $1, %r14
    jz      .L_store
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
    # Store 4 results (each 4 doubles = 32 bytes)
    vmovupd %ymm0, (%r9)
    vmovupd %ymm1, (%r9,%r13,8)       # row_stride = N*8
    vmovupd %ymm2, (%r9,%r10)         # 2*row_stride
    vmovupd %ymm3, (%r9,%r11)         # 3*row_stride

    addq    $4, %rcx
    jmp     .L_n_loop
.L_n_done:

    incq    %rax
    jmp     .L_m_loop
.L_m_done:

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size mm3, .-mm3
.size gemm_kernel, .-gemm_kernel
