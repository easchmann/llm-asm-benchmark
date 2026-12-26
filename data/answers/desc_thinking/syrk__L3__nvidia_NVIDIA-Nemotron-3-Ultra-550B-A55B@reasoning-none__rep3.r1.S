# syrk.S
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Computes C := alpha * A * A^T + beta * C, updating only the lower triangle (j <= i).
# x86-64, AT&T syntax, GNU as, System V AMD64 ABI.
# Uses AVX2 (256-bit YMM registers). No AVX-512.

.section .text
.balign 32
.globl  syrk
.type   syrk,@function
syrk:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers we will clobber.
    # ------------------------------------------------------------
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument registers (System V AMD64):
    #   RDI = n          (rows of C and A)
    #   RSI = m          (cols of A)
    #   XMM0 = alpha
    #   XMM1 = beta
    #   RDX = C          (double * , n x n row-major)
    #   RCX = A          (const double *, n x m row-major)
    # ------------------------------------------------------------
    movq    %rdi, %r13        # r13 = n
    movq    %rsi, %r14        # r14 = m
    vmovsd  %xmm0, %xmm13     # xmm13 = alpha (keep in xmm)
    vmovsd  %xmm1, %xmm14     # xmm14 = beta  (keep in xmm)
    movq    %rdx, %r15        # r15 = C
    movq    %rcx, %r12        # r12 = A

    # Broadcast alpha and beta to full YMM (4 doubles)
    vbroadcastsd %xmm13, %ymm13   # ymm13 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm14, %ymm14   # ymm14 = [beta,  beta,  beta,  beta]

    # Pre-compute row strides in bytes
    # C row stride = n * 8, A row stride = m * 8
    leaq    (%r13,%r13,1), %rax   # 2*n
    leaq    (%rax,%rax,2), %rax   # 8*n
    movq    %rax, %rbx            # rbx = C_row_stride = n*8
    leaq    (%r14,%r14,1), %rax   # 2*m
    leaq    (%rax,%rax,2), %rax   # 8*m
    movq    %rax, %rbp            # rbp = A_row_stride = m*8

    # ------------------------------------------------------------
    # Outer loop over i = 0 .. n-1
    # ------------------------------------------------------------
    xorq    %rdi, %rdi            # rdi = i
.L_i_loop:
    cmpq    %r13, %rdi
    jge     .L_i_done

    # Compute A_i_ptr = A + i * m * 8
    movq    %r12, %rsi
    imulq   %rbp, %rdi, %rax
    addq    %r12, %rsi        # rsi = A_i_ptr

    # Compute C_i_ptr = C + i * n * 8
    movq    %r15, %rcx
    imulq   %rbx, %rdi, %rax
    addq    %r15, %rcx        # rcx = C_i_ptr

    movq    %rdi, %r8         # r8 = i (limit for j)

    xorq    %r9, %r9          # j_base = 0
.L_j_base_loop:
    cmpq    %r8, %r9
    jg      .L_j_base_done

    # Initialize 4 accumulators to zero
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4

    # Pointers to A[j_base][0]
    movq    %r12, %r10
    imulq   %rbp, %r9, %rax
    addq    %r12, %r10        # r10 = A_j_base_ptr

    xorq    %rax, %rax        # k = 0
.L_k_loop_vec:
    cmpq    %r14, %rax
    jge     .L_k_loop_vec_done

    # Load A_i[k..k+3] (4 doubles) -> ymm0
    vmovupd (%rsi,%rax,8), %ymm0

    # For each jj=0..3, if j_base+jj <= i, load A[j][k..k+3] and FMA
    # jj=0
    movq    %r9, %rdx
    addq    $0, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_jj1
    vmovupd (%r10,%rax,8), %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm1
.L_k_jj1:
    # jj=1
    movq    %r9, %rdx
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_jj2
    leaq    (%r10,%rbp), %rdx
    vmovupd (%rdx,%rax,8), %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm2
.L_k_jj2:
    # jj=2
    movq    %r9, %rdx
    addq    $2, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_jj3
    leaq    (%r10,%rbp,2), %rdx
    vmovupd (%rdx,%rax,8), %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm3
.L_k_jj3:
    # jj=3
    movq    %r9, %rdx
    addq    $3, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_jj_done
    leaq    (%r10,%rbp,2), %rdx
    addq    %rbp, %rdx            # rdx = r10 + 3*rbp
    vmovupd (%rdx,%rax,8), %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm4
.L_k_jj_done:

    addq    $4, %rax
    jmp     .L_k_loop_vec

.L_k_loop_vec_done:
    # Remainder k loop (m % 4)
    movq    %r14, %rdx
    andq    $3, %rdx              # rdx = m % 4
    testq   %rdx, %rdx
    jz      .L_k_rem_done
    # Scalar remainder
    movq    %rax, %r11            # r11 = k (multiple of 4)
.L_k_rem_loop:
    cmpq    %r14, %r11
    jge     .L_k_rem_done
    # Load A_i[k] scalar
    vmovsd  (%rsi,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm0     # broadcast to 4 lanes
    # For each jj
    # jj=0
    movq    %r9, %rdx
    addq    $0, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_rem_jj1
    vmovsd  (%r10,%r11,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm1
.L_k_rem_jj1:
    # jj=1
    movq    %r9, %rdx
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_rem_jj2
    leaq    (%r10,%rbp), %rdx
    vmovsd  (%rdx,%r11,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm2
.L_k_rem_jj2:
    # jj=2
    movq    %r9, %rdx
    addq    $2, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_rem_jj3
    leaq    (%r10,%rbp,2), %rdx
    vmovsd  (%rdx,%r11,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm3
.L_k_rem_jj3:
    # jj=3
    movq    %r9, %rdx
    addq    $3, %rdx
    cmpq    %r8, %rdx
    jg      .L_k_rem_jj_done
    leaq    (%r10,%rbp,2), %rdx
    addq    %rbp, %rdx
    vmovsd  (%rdx,%r11,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm4
.L_k_rem_jj_done:
    incq    %r11
    jmp     .L_k_rem_loop

.L_k_rem_done:
    # Now we have accumulators in ymm1..ymm4 for j_base..j_base+3.
    # Apply alpha and beta, store to C[i][j_base..j_base+3]
    # Load C values
    # jj=0
    movq    %r9, %rdx
    addq    $0, %rdx
    cmpq    %r8, %rdx
    jg      .L_store_jj1
    vmovsd  (%rcx,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0      # beta * C
    vmulsd  %xmm13, %xmm1, %xmm5      # alpha * acc (low lane)
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r9,8)
.L_store_jj1:
    # jj=1
    movq    %r9, %rdx
    addq    $1, %rdx
    cmpq    %r8, %rdx
    jg      .L_store_jj2
    vmovsd  8(%rcx,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vextractf128 $0, %ymm2, %xmm5     # low lane of ymm2
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rcx,%r9,8)
.L_store_jj2:
    # jj=2
    movq    %r9, %rdx
    addq    $2, %rdx
    cmpq    %r8, %rdx
    jg      .L_store_jj3
    vmovsd  16(%rcx,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vextractf128 $0, %ymm3, %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%rcx,%r9,8)
.L_store_jj3:
    # jj=3
    movq    %r9, %rdx
    addq    $3, %rdx
    cmpq    %r8, %rdx
    jg      .L_store_done
    vmovsd  24(%rcx,%r9,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vextractf128 $0, %ymm4, %xmm5
    vmulsd  %xmm13, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%rcx,%r9,8)
.L_store_done:

    addq    $4, %r9
    jmp     .L_j_base_loop

.L_j_base_done:
    incq    %rdi
    jmp     .L_i_loop

.L_i_done:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
