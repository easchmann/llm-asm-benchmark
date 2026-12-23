.section .text
.align 16
.globl gemm
.type gemm, @function

gemm:
    # System V AMD64 ABI calling convention:
    # RDI = ni, RSI = nj, RDX = nk
    # XMM0 = alpha, XMM1 = beta
    # R8 = C, R9 = A, [RSP+8] = B (after saving callee-saved regs)
    # Callee-saved registers: RBX, RBP, R12-R15

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # r15 = ni
    movq    %rsi, %r14        # r14 = nj
    movq    %rdx, %r13        # r13 = nk
    movq    %r8,  %r12        # r12 = C
    movq    %r9,  %r11        # r11 = A
    movq    56(%rsp), %r10    # r10 = B (56 = 6*8 saved regs + 8 return addr)

    # Broadcast alpha to ymm0 (4 doubles)
    vbroadcastsd %xmm0, %ymm0
    # Broadcast beta to ymm1
    vbroadcastsd %xmm1, %ymm1

    xorq    %rbp, %rbp        # i = 0

.loop_i:
    cmpq    %r15, %rbp
    jge     .end_i

    # Compute C_row = C + i * nj * 8
    movq    %rbp, %rax
    imulq   %r14, %rax        # rax = i * nj
    leaq    (%r12,%rax,8), %r8    # r8 = C_row

    # Compute A_row = A + i * nk * 8
    movq    %rbp, %rax
    imulq   %r13, %rax        # rax = i * nk
    leaq    (%r11,%rax,8), %r9    # r9 = A_row

    # Scale C_row by beta (vectorized by 4)
    xorq    %rbx, %rbx        # j = 0
.loop_j_scale_vec:
    leaq    (%r14), %rax
    subq    %rbx, %rax        # rax = nj - j
    cmpq    $4, %rax
    jl      .loop_j_scale_scalar

    vmovupd (%r8,%rbx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .loop_j_scale_vec

.loop_j_scale_scalar:
    cmpq    %r14, %rbx
    jge     .end_j_scale
    vmovsd  (%r8,%rbx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rbx,8)
    incq    %rbx
    jmp     .loop_j_scale_scalar
.end_j_scale:

    # Main K-loop
    xorq    %rsi, %rsi        # k = 0
.loop_k:
    cmpq    %r13, %rsi
    jge     .end_k

    # Load A[i, k] and broadcast to ymm2
    vmovsd  (%r9,%rsi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Compute B_row_k = B + k * nj * 8
    movq    %rsi, %rax
    imulq   %r14, %rax        # rax = k * nj
    leaq    (%r10,%rax,8), %rdx   # rdx = B_row_k

    # Inner loop over j (vectorized by 4)
    xorq    %rbx, %rbx        # j = 0
.loop_j_vec:
    leaq    (%r14), %rax
    subq    %rbx, %rax        # rax = nj - j
    cmpq    $4, %rax
    jl      .loop_j_scalar

    # Load B[k, j:j+4]
    vmovupd (%rdx,%rbx,8), %ymm3
    # FMA: ymm3 = alpha * A_ik * B_kj + C_ij (C_ij already scaled by beta)
    vfmadd231pd %ymm0, %ymm2, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    jmp     .loop_j_vec

.loop_j_scalar:
    cmpq    %r14, %rbx
    jge     .end_j_vec

    # Load B[k, j] (scalar)
    vmovsd  (%rdx,%rbx,8), %xmm3
    # Load C[i, j] (scalar)
    vmovsd  (%r8,%rbx,8), %xmm5
    # Compute alpha * A_ik (scalar)
    vmulsd  %xmm0, %xmm2, %xmm4
    # FMA: C_ij += alpha * A_ik * B_kj
    vfmadd231sd %xmm4, %xmm3, %xmm5
    vmovsd  %xmm5, (%r8,%rbx,8)
    incq    %rbx
    jmp     .loop_j_scalar
.end_j_vec:

    incq    %rsi              # k++
    jmp     .loop_k
.end_k:

    incq    %rbp              # i++
    jmp     .loop_i
.end_i:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
