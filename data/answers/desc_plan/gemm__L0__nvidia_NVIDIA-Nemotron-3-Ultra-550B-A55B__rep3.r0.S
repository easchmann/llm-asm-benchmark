.text
.globl gemm
.type gemm, @function
gemm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move integer arguments to callee-saved registers
    movq    %rdi, %rbx        # ni
    movq    %rsi, %r12        # nj
    movq    %rdx, %r13        # nk
    movq    %rcx, %r14        # C
    movq    %r8,  %r15        # A
    movq    %r9,  %rbp        # B

    # Broadcast alpha and beta to full YMM vectors
    vbroadcastsd  %xmm0, %ymm0        # alpha
    vbroadcastsd  %xmm1, %ymm1        # beta

    # Precompute strides (in bytes)
    movq    %r12, %r10                # nj
    salq    $3, %r10                  # stride_C = stride_B = nj * 8
    movq    %r13, %r11                # nk
    salq    $3, %r11                  # stride_A = nk * 8

    # Initialize row pointers for the first outer iteration
    movq    %r14, %rdi                # C_row = C
    movq    %r15, %rsi                # A_row = A

    # Outer loop over i (0 .. ni-1)
    xorq    %rax, %rax                # i = 0
.Louter_loop:
    cmpq    %rbx, %rax
    jge     .Louter_loop_done

    # ------------------------------------------------------------
    # Scale current C row by beta: C[i][j] *= beta
    # ------------------------------------------------------------
    movq    %r12, %r9
    andq    $-4, %r9                  # r9 = nj & ~3 (last index for vector loop)
    xorq    %r8, %r8                  # j = 0
    cmpq    %r9, %r8
    jge     .Lbeta_scalar_loop

.Lbeta_vector_loop:
    vmovupd (%rdi,%r8,8), %ymm4       # load 4 doubles from C
    vmulpd  %ymm1, %ymm4              # ymm4 *= beta
    vmovupd %ymm4, (%rdi,%r8,8)       # store back
    addq    $4, %r8
    cmpq    %r9, %r8
    jl      .Lbeta_vector_loop

.Lbeta_scalar_loop:
    cmpq    %r12, %r8
    jge     .Lbeta_scale_done
    movsd   (%rdi,%r8,8), %xmm4       # load scalar
    mulsd   %xmm1, %xmm4              # multiply by beta
    movsd   %xmm4, (%rdi,%r8,8)       # store scalar
    incq    %r8
    jmp     .Lbeta_scalar_loop

.Lbeta_scale_done:

    # ------------------------------------------------------------
    # Middle loop over k (0 .. nk-1)
    # ------------------------------------------------------------
    xorq    %rcx, %rcx                # k = 0
    movq    %rbp, %rdx                # B_row = B

.Lmiddle_loop:
    cmpq    %r13, %rcx
    jge     .Lmiddle_loop_done

    # Load A[i][k] and broadcast to YMM2
    vmovsd  (%rsi,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Compute alpha * a (vector and scalar)
    vmulpd  %ymm2, %ymm0, %ymm5       # ymm5 = alpha * a (vector)
    vmulsd  %xmm2, %xmm0, %xmm6       # xmm6 = alpha * a (scalar)

    # --------------------------------------------------------
    # Inner loop over j (0 .. nj-1) with step 4
    # --------------------------------------------------------
    xorq    %r8, %r8                  # j = 0
    cmpq    %r9, %r8
    jge     .Linner_scalar_loop

.Linner_vector_loop:
    vmovupd (%rdx,%r8,8), %ymm3       # load B[k][j:j+4]
    vmovupd (%rdi,%r8,8), %ymm4       # load C[i][j:j+4]
    vmulpd  %ymm5, %ymm3              # ymm3 = (alpha*a) * B_vec
    vaddpd  %ymm3, %ymm4              # ymm4 = C_vec + ymm3
    vmovupd %ymm4, (%rdi,%r8,8)       # store updated C
    addq    $4, %r8
    cmpq    %r9, %r8
    jl      .Linner_vector_loop

.Linner_scalar_loop:
    cmpq    %r12, %r8
    jge     .Linner_loop_done
    movsd   (%rdx,%r8,8), %xmm3       # load B scalar
    mulsd   %xmm6, %xmm3              # multiply by alpha*a
    movsd   (%rdi,%r8,8), %xmm4       # load C scalar
    addsd   %xmm3, %xmm4              # accumulate
    movsd   %xmm4, (%rdi,%r8,8)       # store C scalar
    incq    %r8
    jmp     .Linner_scalar_loop

.Linner_loop_done:

    # Next k
    addq    $1, %rcx
    addq    %r10, %rdx                # B_row += stride_B
    jmp     .Lmiddle_loop

.Lmiddle_loop_done:

    # Next i
    addq    $1, %rax
    addq    %r10, %rdi                # C_row += stride_C
    addq    %r11, %rsi                # A_row += stride_A
    jmp     .Louter_loop

.Louter_loop_done:

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
