.globl gemm
.type gemm, @function
.align 16
gemm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    #   rdi = ni, rsi = nj, rdx = nk
    #   xmm0 = alpha, xmm1 = beta
    #   rcx = C, r8 = A, r9 = B

    movq    %rdi, %r10        # r10 = ni (loop count)
    movq    %rsi, %r11        # r11 = nj (loop count for j)
    movq    %rdx, %r12        # r12 = nk (loop count for k)
    movq    %rcx, %rdi        # rdi = current C row pointer (bytes)
    movq    %r8,  %rsi        # rsi = current A row pointer (bytes)
    movq    %r9,  %r15        # r15 = B base pointer (bytes)

    # Compute row strides in bytes (elements * 8)
    movq    %r11, %r13        # r13 = nj
    shlq    $3, %r13          # r13 = nj * 8 (stride for C and B rows)
    movq    %r12, %r14        # r14 = nk
    shlq    $3, %r14          # r14 = nk * 8 (stride for A rows)

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm0        # ymm0 = alpha (4 lanes)
    vbroadcastsd  %xmm1, %ymm1        # ymm1 = beta (4 lanes)

    xorq    %rax, %rax        # i = 0
.loop_i:
    cmpq    %r10, %rax
    jge     .end_i

    # Scale row i of C by beta
    xorq    %rcx, %rcx        # j = 0 (element index)
.scale_loop:
    cmpq    %r11, %rcx
    jge     .scale_done
    leaq    4(%rcx), %rdx
    cmpq    %r11, %rdx
    jg      .scale_scalar

    vmovupd (%rdi,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .scale_loop

.scale_scalar:
    vmovsd  (%rdi,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %r11, %rcx
    jl      .scale_scalar

.scale_done:

    # Initialize B_row = B base
    movq    %r15, %rbx        # rbx = current B row pointer (bytes)

    xorq    %rdx, %rdx        # k = 0
.loop_k:
    cmpq    %r12, %rdx
    jge     .end_k

    # Load A[i][k] and compute factor = alpha * A[i][k]
    vmovsd  (%rsi,%rdx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2        # ymm2 = factor (4 lanes)

    # Inner loop over j
    xorq    %rcx, %rcx        # j = 0
.inner_loop:
    cmpq    %r11, %rcx
    jge     .inner_done
    leaq    4(%rcx), %r8
    cmpq    %r11, %r8
    jg      .inner_scalar

    vmovupd (%rbx,%rcx,8), %ymm3        # load B[k][j:j+3]
    vmovupd (%rdi,%rcx,8), %ymm4        # load C[i][j:j+3]
    vmulpd  %ymm2, %ymm3, %ymm3         # ymm3 = factor * B
    vaddpd  %ymm3, %ymm4, %ymm4         # ymm4 = C + factor * B
    vmovupd %ymm4, (%rdi,%rcx,8)        # store
    addq    $4, %rcx
    jmp     .inner_loop

.inner_scalar:
    vmovsd  (%rbx,%rcx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rdi,%rcx,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %r11, %rcx
    jl      .inner_scalar

.inner_done:
    addq    %r13, %rbx        # B_row += nj * 8 (bytes)
    incq    %rdx
    jmp     .loop_k

.end_k:
    addq    %r13, %rdi        # C_row += nj * 8 (bytes)
    addq    %r14, %rsi        # A_row += nk * 8 (bytes)
    incq    %rax
    jmp     .loop_i

.end_i:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size gemm, .-gemm
