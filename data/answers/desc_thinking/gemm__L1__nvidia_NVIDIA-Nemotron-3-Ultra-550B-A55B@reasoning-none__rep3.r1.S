# gemm.S
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# Computes C = beta*C + alpha*A*B
# Matrices are row-major: A(ni,nk), B(nk,nj), C(ni,nj)
# Requirements: GNU as, AT&T syntax, x86-64 Linux System V ABI, SSE2/AVX/AVX2, no AVX-512, no calls.

.section .text
.globl gemm
.type gemm, @function
.align 16

gemm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument registers (System V AMD64 ABI):
    # RDI = ni, RSI = nj, RDX = nk
    # XMM0 = alpha, XMM1 = beta
    # R9  = C
    # Stack: 8(%rsp) = A (after pushing 6 regs, RSP points to saved RBP. Original RSP+8 = R8 (A), RSP+16 = R9 (B)?)
    # Wait: Calling convention: RDI, RSI, RDX, RCX, R8, R9 for first 6 integer/pointer args.
    # Here args are: ni, nj, nk, alpha(double), beta(double), C, A, B.
    # Integer/pointer args: ni(RDI), nj(RSI), nk(RDX), C(RCX), A(R8), B(R9).
    # Floating point args: alpha(XMM0), beta(XMM1).
    # So on entry:
    # RDI=ni, RSI=nj, RDX=nk, RCX=C, R8=A, R9=B
    # XMM0=alpha, XMM1=beta

    movq    %rdi, %r14        # r14 = ni
    movq    %rsi, %r13        # r13 = nj
    movq    %rdx, %r12        # r12 = nk
    movq    %rcx, %r15        # r15 = C
    movq    %r8,  %r8         # r8  = A (already in r8)
    movq    %r9,  %r9         # r9  = B (already in r9)

    # Load alpha, beta into XMM registers and broadcast to YMM
    vmovsd  %xmm0, %xmm13     # xmm13 = alpha
    vmovsd  %xmm1, %xmm14     # xmm14 = beta
    vbroadcastsd %xmm13, %ymm13   # ymm13 = alpha * 4
    vbroadcastsd %xmm14, %ymm14   # ymm14 = beta  * 4

    # Loop over i (rows of A and C)
    xorq    %rax, %rax            # i = 0
.L_outer_i:
    cmpq    %r14, %rax
    jge     .L_done_i

    # Scale C row i by beta
    # C_row_base = r15 + rax * r13 * 8
    movq    %rax, %rdx
    imulq   %r13, %rdx
    shlq    $3, %rdx
    addq    %r15, %rdx            # rdx = &C[i][0]
    movq    %rdx, %r11            # r11 = C_row_base

    xorq    %rbx, %rbx            # j = 0
.L_scale_j_vec:
    cmpq    %r13, %rbx
    jge     .L_scale_j_vec_done

    vmovupd (%r11,%rbx,8), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rbx,8)
    addq    $4, %rbx
    jmp     .L_scale_j_vec
.L_scale_j_vec_done:
    # Remainder for beta scaling
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .L_k_loop_start

    leaq    (%r11,%rbx,8), %rsi   # C pointer for remainder
.L_scale_rem:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_scale_rem

.L_k_loop_start:
    # Loop over k
    xorq    %rbp, %rbp            # k = 0
.L_k_loop:
    cmpq    %r12, %rbp
    jge     .L_done_k

    # Load A[i][k] and broadcast
    # A[i][k] = A + (i*nk + k)*8
    movq    %rax, %rdx
    imulq   %r12, %rdx
    addq    %rbp, %rdx
    shlq    $3, %rdx
    vmovsd  (%r8,%rdx), %xmm0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = A[i][k] * 4

    # Precompute B_row_base = B + k*nj*8
    movq    %rbp, %rdx
    imulq   %r13, %rdx
    shlq    $3, %rdx
    addq    %r9, %rdx             # rdx = &B[k][0]
    movq    %rdx, %r10            # r10 = B_row_base

    # C_row_base already in r11

    # Vectorized j loop (4 doubles per iteration)
    xorq    %rbx, %rbx            # j = 0
.L_j_loop_vec:
    cmpq    %r13, %rbx
    jge     .L_j_loop_vec_done

    vmovupd (%r10,%rbx,8), %ymm1      # Load B[k][j:j+3]
    vmovupd (%r11,%rbx,8), %ymm2      # Load C[i][j:j+3]
    vfmadd231pd %ymm0, %ymm1, %ymm2   # C = C + A_ik * B
    vmovupd %ymm2, (%r11,%rbx,8)      # Store C

    addq    $4, %rbx
    jmp     .L_j_loop_vec
.L_j_loop_vec_done:
    # Remainder loop for j
    movq    %rbx, %rcx
    andq    $3, %rcx
    jz      .L_next_k

    leaq    (%r10,%rbx,8), %rdx   # B pointer
    leaq    (%r11,%rbx,8), %rsi   # C pointer
.L_j_rem:
    vmovsd  (%rdx), %xmm1         # B[k][j]
    vmovsd  (%rsi), %xmm2         # C[i][j]
    vfmadd231sd %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_j_rem

.L_next_k:
    incq    %rbp
    jmp     .L_k_loop

.L_done_k:
    incq    %rax
    jmp     .L_outer_i

.L_done_i:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
