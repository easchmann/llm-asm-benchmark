.section .text
.globl gemm
.type gemm, @function

gemm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Register assignment (per plan)
    # RDI = ni, RSI = nj, RDX = nk
    # XMM0 = alpha, XMM1 = beta
    # RCX = C (base), R8 = A (base), R9 = B (base)
    # ------------------------------------------------------------

    # Compute constant strides: R10 = nj*8, R11 = nk*8
    movq    %rsi, %r10
    salq    $3, %r10                # R10 = nj * 8  (C row stride, B row stride)
    movq    %rdx, %r11
    salq    $3, %r11                # R11 = nk * 8  (A row stride)

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd    %xmm0, %ymm0    # YMM0 = 4 x alpha
    vbroadcastsd    %xmm1, %ymm1    # YMM1 = 4 x beta

    # Initialize running row pointers
    movq    %rcx, %r14              # R14 = C_row_ptr (starts at C)
    movq    %r8,  %r15              # R15 = A_row_ptr (starts at A)

    # Outer loop counter i
    xorq    %r12, %r12              # i = 0

.Louter:
    # --------------------------------------------------------
    # Scale current row of C by beta (C[i][:] *= beta)
    # --------------------------------------------------------
    movq    %rsi, %rbx
    shrq    $2, %rbx                # RBX = nj / 4 (vector iterations)
    xorq    %rax, %rax              # byte offset within row
    testq   %rbx, %rbx
    jz      .Lscalar_beta

.Lvec_beta:
    vmovupd (%r14,%rax), %ymm3      # load 4 doubles from C
    vmulpd  %ymm1, %ymm3, %ymm3     # multiply by beta
    vmovupd %ymm3, (%r14,%rax)      # store back
    addq    $32, %rax               # advance by 4*8 = 32 bytes
    decq    %rbx
    jnz     .Lvec_beta

.Lscalar_beta:
    cmpq    %r10, %rax              # while offset < nj*8
    jge     .Lbeta_done
    vmovsd  (%r14,%rax), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3     # scalar beta in xmm1
    vmovsd  %xmm3, (%r14,%rax)
    addq    $8, %rax
    jmp     .Lscalar_beta

.Lbeta_done:

    # --------------------------------------------------------
    # Middle loop over k (0 .. nk-1)
    # --------------------------------------------------------
    movq    %r9, %rcx               # RCX = B_k_ptr (starts at B)
    xorq    %r13, %r13              # k = 0

.Lmiddle:
    # Load A[i][k] and compute alpha * A[i][k] broadcast
    vmovsd  (%r15,%r13,8), %xmm2    # load A[i][k]
    vbroadcastsd %xmm2, %ymm2       # broadcast to YMM2
    vmulpd  %ymm0, %ymm2, %ymm2     # YMM2 = alpha * A[i][k] (4 copies)

    # Inner loop over j (vectorised by 4)
    movq    %rsi, %rbx
    shrq    $2, %rbx                # RBX = nj / 4
    xorq    %rax, %rax              # byte offset = 0
    testq   %rbx, %rbx
    jz      .Lscalar_accum

.Lvec_accum:
    vmovupd (%r14,%rax), %ymm3      # load C[i][j:j+3]
    vmovupd (%rcx,%rax), %ymm4      # load B[k][j:j+3]
    vmulpd  %ymm2, %ymm4, %ymm4     # alpha*A[i][k] * B[k][j:j+3]
    vaddpd  %ymm4, %ymm3, %ymm3     # accumulate into C
    vmovupd %ymm3, (%r14,%rax)      # store back
    addq    $32, %rax
    decq    %rbx
    jnz     .Lvec_accum

.Lscalar_accum:
    cmpq    %r10, %rax              # while offset < nj*8
    jge     .Laccum_done
    vmovsd  (%r14,%rax), %xmm3
    vmovsd  (%rcx,%rax), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4     # xmm2 low = alpha*A[i][k]
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%rax)
    addq    $8, %rax
    jmp     .Lscalar_accum

.Laccum_done:
    # Advance to next row of B (k++)
    addq    %r10, %rcx              # B_k_ptr += nj*8
    incq    %r13
    cmpq    %rdx, %r13              # compare k with nk
    jl      .Lmiddle

    # --------------------------------------------------------
    # Advance to next row of C and A (i++)
    # --------------------------------------------------------
    addq    %r10, %r14              # C_row_ptr += nj*8
    addq    %r11, %r15              # A_row_ptr += nk*8
    incq    %r12
    cmpq    %rdi, %r12              # compare i with ni
    jl      .Louter

    # Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemm, .-gemm
