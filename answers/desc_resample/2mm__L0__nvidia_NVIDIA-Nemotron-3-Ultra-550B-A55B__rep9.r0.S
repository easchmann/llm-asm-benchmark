.section .text
.globl mm2
.type mm2, @function
mm2:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument mapping (System V AMD64 ABI):
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl
    # XMM0 = alpha, XMM1 = beta
    # R8 = tmp, R9 = A
    # Stack: 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D  (after return address)
    # After pushing 6 registers, stack arguments are at 56(%rsp), 64(%rsp), 72(%rsp)

    movq    %rdi, %rbx        # ni
    movq    %rsi, %rbp        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8,  %r14        # tmp
    movq    %r9,  %r15        # A
    movq    56(%rsp), %r10    # B
    movq    64(%rsp), %r11    # C
    movq    72(%rsp), %r8     # D

    # ============================================================
    # Part 1: tmp = alpha * A * B
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    # ============================================================
    xorq    %rax, %rax        # i = 0
.L_i_loop1:
    cmpq    %rbx, %rax
    jge     .L_i_loop1_end

    # Compute tmp_row_base = tmp + i * nj * 8
    movq    %rax, %rcx
    imulq   %rbp, %rcx                # rcx = i * nj
    leaq    (%r14,%rcx,8), %r9        # r9 = tmp_row_base

    # Zero tmp row (nj elements)
    vxorpd  %ymm0, %ymm0, %ymm0       # zero vector
    xorq    %rdx, %rdx                # j = 0
.L_zero_loop:
    cmpq    %rbp, %rdx
    jge     .L_zero_done
    leaq    4(%rdx), %rsi
    cmpq    %rbp, %rsi
    jg      .L_zero_scalar
    vmovupd %ymm0, (%r9,%rdx,8)
    addq    $4, %rdx
    jmp     .L_zero_loop
.L_zero_scalar:
    vmovsd  %xmm0, (%r9,%rdx,8)
    incq    %rdx
    jmp     .L_zero_loop
.L_zero_done:

    # k loop (0 to nk-1)
    xorq    %rdx, %rdx                # k = 0
.L_k_loop1:
    cmpq    %r12, %rdx
    jge     .L_k_loop1_end

    # Load a = alpha * A[i*nk + k]
    movq    %rax, %rsi
    imulq   %r12, %rsi                # rsi = i * nk
    addq    %rdx, %rsi                # rsi = i*nk + k
    vmovsd  (%r15,%rsi,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2       # xmm2 = alpha * A_ik
    vbroadcastsd %xmm2, %ymm2         # broadcast to ymm2

    # Compute B_row_base = B + k * nj * 8
    movq    %rdx, %rsi
    imulq   %rbp, %rsi                # rsi = k * nj
    leaq    (%r10,%rsi,8), %rsi       # rsi = B_row_base

    # j loop (vectorized by 4)
    xorq    %rcx, %rcx                # j = 0
.L_j_loop1:
    cmpq    %rbp, %rcx
    jge     .L_j_loop1_end
    leaq    4(%rcx), %rdi
    cmpq    %rbp, %rdi
    jg      .L_j_loop1_scalar

    vmovupd (%rsi,%rcx,8), %ymm3      # load B[k*nj + j .. j+3]
    vmovupd (%r9,%rcx,8), %ymm4       # load tmp[i*nj + j .. j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm4   # tmp += a * B
    vmovupd %ymm4, (%r9,%rcx,8)       # store tmp
    addq    $4, %rcx
    jmp     .L_j_loop1
.L_j_loop1_scalar:
    vmovsd  (%rsi,%rcx,8), %xmm3
    vmovsd  (%r9,%rcx,8), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4
    vmovsd  %xmm4, (%r9,%rcx,8)
    incq    %rcx
    jmp     .L_j_loop1
.L_j_loop1_end:

    incq    %rdx
    jmp     .L_k_loop1
.L_k_loop1_end:

    incq    %rax
    jmp     .L_i_loop1
.L_i_loop1_end:

    # ============================================================
    # Part 2: D = beta * D + tmp * C
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # ============================================================
    # Broadcast beta to ymm1 for vector scaling
    vbroadcastsd %xmm1, %ymm1

    xorq    %rax, %rax        # i = 0
.L_i_loop2:
    cmpq    %rbx, %rax
    jge     .L_i_loop2_end

    # Compute D_row_base = D + i * nl * 8
    movq    %rax, %rcx
    imulq   %r13, %rcx                # rcx = i * nl
    leaq    (%r8,%rcx,8), %r9         # r9 = D_row_base

    # Scale D row by beta
    xorq    %rdx, %rdx                # j = 0
.L_scale_loop:
    cmpq    %r13, %rdx
    jge     .L_scale_done
    leaq    4(%rdx), %rsi
    cmpq    %r13, %rsi
    jg      .L_scale_scalar
    vmovupd (%r9,%rdx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rdx,8)
    addq    $4, %rdx
    jmp     .L_scale_loop
.L_scale_scalar:
    vmovsd  (%r9,%rdx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%rdx,8)
    incq    %rdx
    jmp     .L_scale_loop
.L_scale_done:

    # k loop over nj (0 to nj-1)
    xorq    %rdx, %rdx                # k = 0
.L_k_loop2:
    cmpq    %rbp, %rdx
    jge     .L_k_loop2_end

    # Load t = tmp[i*nj + k]
    movq    %rax, %rsi
    imulq   %rbp, %rsi                # rsi = i * nj
    addq    %rdx, %rsi                # rsi = i*nj + k
    vmovsd  (%r14,%rsi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2         # broadcast t to ymm2

    # C_row_base = C + k * nl * 8
    movq    %rdx, %rsi
    imulq   %r13, %rsi                # rsi = k * nl
    leaq    (%r11,%rsi,8), %rsi       # rsi = C_row_base

    # j loop over nl (vectorized by 4)
    xorq    %rcx, %rcx                # j = 0
.L_j_loop2:
    cmpq    %r13, %rcx
    jge     .L_j_loop2_end
    leaq    4(%rcx), %rdi
    cmpq    %r13, %rdi
    jg      .L_j_loop2_scalar

    vmovupd (%rsi,%rcx,8), %ymm3      # load C[k*nl + j .. j+3]
    vmovupd (%r9,%rcx,8), %ymm4       # load D[i*nl + j .. j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm4   # D += t * C
    vmovupd %ymm4, (%r9,%rcx,8)       # store D
    addq    $4, %rcx
    jmp     .L_j_loop2
.L_j_loop2_scalar:
    vmovsd  (%rsi,%rcx,8), %xmm3
    vmovsd  (%r9,%rcx,8), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4
    vmovsd  %xmm4, (%r9,%rcx,8)
    incq    %rcx
    jmp     .L_j_loop2
.L_j_loop2_end:

    incq    %rdx
    jmp     .L_k_loop2
.L_k_loop2_end:

    incq    %rax
    jmp     .L_i_loop2
.L_i_loop2_end:

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
