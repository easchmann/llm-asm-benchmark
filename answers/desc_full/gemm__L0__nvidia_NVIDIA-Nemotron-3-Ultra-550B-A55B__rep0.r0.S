# gemm.s - AVX2 implementation of GEMM: C = beta*C + alpha*A*B
# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)

.section .text
.globl gemm
.type gemm, @function
.cfi_startproc
gemm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24
    pushq   %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -32
    pushq   %r14
    .cfi_def_cfa_offset 40
    .cfi_offset %r14, -40
    pushq   %r15
    .cfi_def_cfa_offset 48
    .cfi_offset %r15, -48

    # Argument registers (System V AMD64):
    # rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    # Move integer arguments to callee-saved registers
    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %rcx, %r15          # r15 = C base pointer
    # r8 = A base, r9 = B base (keep in caller-saved)

    # Save alpha, beta in xmm4, xmm5 (caller-saved, but we don't call functions)
    vmovsd  %xmm0, %xmm4        # xmm4 = alpha
    vmovsd  %xmm1, %xmm5        # xmm5 = beta

    # Precompute nj*8 (bytes per row) in rdi (caller-saved, free after this)
    movq    %r13, %rdi
    shlq    $3, %rdi            # rdi = nj * 8

    # Outer loop over i (rows of A and C)
    xorq    %rbx, %rbx          # i = 0
.i_loop:
    cmpq    %r12, %rbx
    jge     .i_end

    # Compute C_row = C + i * nj * 8
    movq    %rbx, %rax
    imulq   %r13, %rax          # i * nj
    shlq    $3, %rax            # *8
    addq    %r15, %rax
    movq    %rax, %r10          # r10 = C_row (constant for this i)

    # Scale C_row by beta (C[i][j] *= beta)
    vbroadcastsd %xmm5, %ymm0   # ymm0 = beta
    xorq    %rcx, %rcx          # j = 0
    movq    %r13, %rdx
    shrq    $2, %rdx            # vector iterations = nj / 4
    testq   %rdx, %rdx
    jz      .scale_scalar
.scale_vec:
    vmovupd (%r10,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1     # ymm1 = ymm1 * beta
    vmovupd %ymm1, (%r10,%rcx,8)
    addq    $4, %rcx
    decq    %rdx
    jnz     .scale_vec
.scale_scalar:
    movq    %r13, %rdx
    andq    $3, %rdx            # remainder = nj % 4
    testq   %rdx, %rdx
    jz      .scale_done
    # rdx = remainder count, rcx = offset (already at nj & ~3)
.scale_scalar_loop:
    vmovsd  (%r10,%rcx,8), %xmm1
    vmulsd  %xmm5, %xmm1, %xmm1     # xmm1 = xmm1 * beta
    vmovsd  %xmm1, (%r10,%rcx,8)
    incq    %rcx
    decq    %rdx
    jnz     .scale_scalar_loop
.scale_done:

    # Initialize B_row pointer for k=0
    movq    %r9, %r11           # r11 = B_row

    # Inner loop over k
    xorq    %rsi, %rsi          # k = 0
.k_loop:
    cmpq    %r14, %rsi
    jge     .k_end

    # Load A[i][k] and compute alpha * A[i][k]
    movq    %rbx, %rax
    imulq   %r14, %rax          # i * nk
    addq    %rsi, %rax          # + k
    vmovsd  (%r8,%rax,8), %xmm0     # xmm0 = A[i][k]
    vmulsd  %xmm4, %xmm0, %xmm0     # xmm0 = alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm0       # ymm0 = broadcast(alpha * A[i][k])

    # Vectorized loop over j (step 4)
    xorq    %rcx, %rcx          # j = 0
    movq    %r13, %rdx
    shrq    $2, %rdx            # vector iterations
    testq   %rdx, %rdx
    jz      .k_scalar
.k_vec:
    vmovupd (%r11,%rcx,8), %ymm1      # load B[k][j:j+4]
    vmovupd (%r10,%rcx,8), %ymm2      # load C[i][j:j+4]
    vfmadd231pd %ymm1, %ymm0, %ymm2   # ymm2 = ymm2 + ymm0 * ymm1
    vmovupd %ymm2, (%r10,%rcx,8)      # store C
    addq    $4, %rcx
    decq    %rdx
    jnz     .k_vec

    # Scalar remainder loop
.k_scalar:
    movq    %rcx, %rdx          # rdx = offset (multiple of 4)
    movq    %r13, %rcx
    andq    $3, %rcx            # rcx = remainder count
    testq   %rcx, %rcx
    jz      .k_next
.k_scalar_loop:
    vmovsd  (%r11,%rdx,8), %xmm1
    vmovsd  (%r10,%rdx,8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2   # xmm2 = xmm2 + xmm0 * xmm1
    vmovsd  %xmm2, (%r10,%rdx,8)
    incq    %rdx
    decq    %rcx
    jnz     .k_scalar_loop

.k_next:
    # Advance B_row to next row of B
    addq    %rdi, %r11          # B_row += nj * 8
    incq    %rsi                # k++
    jmp     .k_loop
.k_end:

    incq    %rbx                # i++
    jmp     .i_loop
.i_end:

    # Epilogue: restore callee-saved registers
    popq    %r15
    .cfi_def_cfa_offset 40
    popq    %r14
    .cfi_def_cfa_offset 32
    popq    %r13
    .cfi_def_cfa_offset 24
    popq    %r12
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc
.size gemm, .-gemm
