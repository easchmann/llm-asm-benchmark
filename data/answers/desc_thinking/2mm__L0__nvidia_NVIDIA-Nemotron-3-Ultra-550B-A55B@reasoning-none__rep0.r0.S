.section .text
.globl mm2
.type mm2, @function
mm2:
    # Register allocation (System V AMD64 ABI):
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl
    # R8  = &alpha, R9 = &beta
    # Stack: [RSP+0] = &tmp, [RSP+8] = &A, [RSP+16] = &B, [RSP+24] = &C, [RSP+32] = &D

    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load scalar arguments from memory (passed by reference)
    movq    8(%r8), %rax        # dummy load to avoid unused reg warning? No, R8 is pointer.
    movsd   (%r8), %xmm0        # xmm0 = alpha
    movsd   (%r9), %xmm1        # xmm1 = beta

    # Broadcast alpha and beta to YMM registers for vector use
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm1   # ymm1 = [beta, beta, beta, beta]

    # Load array pointers from stack
    movq    0(%rsp),  %r8       # r8  = &tmp (after pushes, original RSP+40 -> RSP+0 relative to new RSP? Let's calc)
    # After 6 pushes (48 bytes), stack args are at RSP+48, RSP+56, RSP+64, RSP+72, RSP+80
    movq    48(%rsp), %r9       # r9  = &A
    movq    56(%rsp), %r10      # r10 = &B
    movq    64(%rsp), %r11      # r11 = &C
    movq    72(%rsp), %r12      # r12 = &D
    movq    80(%rsp), %r13      # r13 = &tmp (Wait, first arg is tmp at 0(%rsp) relative to caller RSP. Caller pushes RDI,RSI,RDX,RCX,R8,R9? No.)
    # System V: First 6 args in RDI,RSI,RDX,RCX,R8,R9. Rest on stack.
    # Arg 7 (tmp) at [RSP+8] on entry (after return addr).
    # Arg 8 (A) at [RSP+16]
    # Arg 9 (B) at [RSP+24]
    # Arg 10 (C) at [RSP+32]
    # Arg 11 (D) at [RSP+40]
    # We pushed RBP, RBX, R12, R13, R14, R15 (6 regs * 8 = 48 bytes).
    # So addresses are now at RSP + 48 + offset.
    # tmp: RSP + 48 + 8 = 56(%rsp)
    # A:   RSP + 48 + 16 = 64(%rsp)
    # B:   RSP + 48 + 24 = 72(%rsp)
    # C:   RSP + 48 + 32 = 80(%rsp)
    # D:   RSP + 48 + 40 = 88(%rsp)

    movq    56(%rsp), %r8       # r8  = &tmp
    movq    64(%rsp), %r9       # r9  = &A
    movq    72(%rsp), %r10      # r10 = &B
    movq    80(%rsp), %r11      # r11 = &C
    movq    88(%rsp), %r12      # r12 = &D

    # Save loop bounds to callee-saved registers
    movq    %rdi, %r13          # r13 = ni
    movq    %rsi, %r14          # r14 = nj
    movq    %rdx, %r15          # r15 = nk
    movq    %rcx, %rbp          # rbp = nl

    # ---------------------------------------------------------
    # Phase 1: tmp = alpha * A * B   (tmp is ni x nj, A is ni x nk, B is nk x nj)
    # Loop i (0..ni-1)
    #   Loop k (0..nk-1)
    #     Load A[i,k], broadcast
    #     Loop j (0..nj-1, step 4)
    #       Load B[k, j:j+3]
    #       Load tmp[i, j:j+3]
    #       tmp += alpha * A_ik * B_kj
    #       Store tmp
    # ---------------------------------------------------------

    xorq    %rdi, %rdi          # i = 0
.loop_i_1:
    cmpq    %r13, %rdi
    jge     .end_loop_i_1

    xorq    %rsi, %rsi          # k = 0
.loop_k_1:
    cmpq    %r15, %rsi
    jge     .end_loop_k_1

    # Load A[i, k]
    # A is row-major: A[i*nk + k]
    # Address = r9 + (rdi * r15 + rsi) * 8
    movq    %rdi, %rax
    imulq   %r15, %rax          # rax = i * nk
    addq    %rsi, %rax          # rax = i*nk + k
    leaq    (%r9,%rax,8), %rax  # rax = &A[i,k]
    movsd   (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = [A_ik, A_ik, A_ik, A_ik]

    # Multiply by alpha: ymm2 = alpha * A_ik
    vmulpd  %ymm0, %ymm2, %ymm2 # ymm2 = alpha * A_ik

    xorq    %rdx, %rdx          # j = 0
.loop_j_1:
    cmpq    %r14, %rdx
    jge     .end_loop_j_1

    # Check if we can do vector load (j + 4 <= nj)
    leaq    4(%rdx), %rax
    cmpq    %r14, %rax
    jg      .scalar_loop_j_1    # Not enough for vector, go scalar

    # Vector path (j, j+1, j+2, j+3)
    # B[k, j:j+3]: B is nk x nj, row-major. Row k, cols j..j+3. Address = r10 + (rsi * r14 + rdx) * 8
    movq    %rsi, %rax
    imulq   %r14, %rax          # rax = k * nj
    addq    %rdx, %rax          # rax = k*nj + j
    leaq    (%r10,%rax,8), %rax # rax = &B[k, j]
    vmovupd (%rax), %ymm3       # ymm3 = B[k, j:j+3]

    # tmp[i, j:j+3]: tmp is ni x nj. Address = r8 + (rdi * r14 + rdx) * 8
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    leaq    (%r8,%rax,8), %rax  # rax = &tmp[i, j]
    vmovupd (%rax), %ymm4       # ymm4 = tmp[i, j:j+3]

    # fmadd: tmp = tmp + alpha*A_ik * B_kj
    vfmadd231pd %ymm2, %ymm3, %ymm4  # ymm4 = ymm4 + ymm2 * ymm3

    vmovupd %ymm4, (%rax)       # Store back to tmp

    addq    $4, %rdx            # j += 4
    jmp     .loop_j_1

.scalar_loop_j_1:
    # Scalar cleanup for remaining j
    cmpq    %r14, %rdx
    jge     .end_loop_j_1

    # B[k, j]
    movq    %rsi, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    movsd   (%r10,%rax,8), %xmm3

    # tmp[i, j]
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rdx, %rax
    leaq    (%r8,%rax,8), %rax
    movsd   (%rax), %xmm4

    # tmp += alpha * A_ik * B_kj
    vmulsd  %xmm2, %xmm3, %xmm3  # xmm3 = alpha*A_ik * B_kj (xmm2 is broadcast scalar)
    vaddsd  %xmm3, %xmm4, %xmm4
    movsd   %xmm4, (%rax)

    incq    %rdx
    jmp     .scalar_loop_j_1

.end_loop_j_1:
    incq    %rsi                # k++
    jmp     .loop_k_1

.end_loop_k_1:
    incq    %rdi                # i++
    jmp     .loop_i_1

.end_loop_i_1:

    # ---------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # Loop i (0..ni-1)
    #   Loop k (0..nj-1)
    #     Load tmp[i,k], broadcast
    #     Loop j (0..nl-1, step 4)
    #       Load C[k, j:j+3]
    #       Load D[i, j:j+3]
    #       D = D * beta + tmp_ik * C_kj
    #       Store D
    # ---------------------------------------------------------

    xorq    %rdi, %rdi          # i = 0
.loop_i_2:
    cmpq    %r13, %rdi
    jge     .end_loop_i_2

    xorq    %rsi, %rsi          # k = 0
.loop_k_2:
    cmpq    %r14, %rsi
    jge     .end_loop_k_2

    # Load tmp[i, k]
    # tmp is ni x nj. Address = r8 + (rdi * r14 + rsi) * 8
    movq    %rdi, %rax
    imulq   %r14, %rax
    addq    %rsi, %rax
    leaq    (%r8,%rax,8), %rax
    movsd   (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = [tmp_ik, tmp_ik, tmp_ik, tmp_ik]

    xorq    %rdx, %rdx          # j = 0
.loop_j_2:
    cmpq    %rbp, %rdx          # rbp = nl
    jge     .end_loop_j_2

    leaq    4(%rdx), %rax
    cmpq    %rbp, %rax
    jg      .scalar_loop_j_2

    # Vector path
    # C[k, j:j+3]: C is nj x nl. Row k, cols j..j+3. Address = r11 + (rsi * rbp + rdx) * 8
    movq    %rsi, %rax
    imulq   %rbp, %rax
    addq    %rdx, %rax
    leaq    (%r11,%rax,8), %rax
    vmovupd (%rax), %ymm3       # ymm3 = C[k, j:j+3]

    # D[i, j:j+3]: D is ni x nl. Address = r12 + (rdi * rbp + rdx) * 8
    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rdx, %rax
    leaq    (%r12,%rax,8), %rax
    vmovupd (%rax), %ymm4       # ymm4 = D[i, j:j+3]

    # D = D * beta + tmp_ik * C_kj
    # ymm4 = ymm4 * beta + ymm2 * ymm3
    vmulpd  %ymm1, %ymm4, %ymm4  # ymm4 = D * beta
    vfmadd231pd %ymm2, %ymm3, %ymm4 # ymm4 = ymm4 + tmp_ik * C_kj

    vmovupd %ymm4, (%rax)       # Store D

    addq    $4, %rdx
    jmp     .loop_j_2

.scalar_loop_j_2:
    cmpq    %rbp, %rdx
    jge     .end_loop_j_2

    # C[k, j]
    movq    %rsi, %rax
    imulq   %rbp, %rax
    addq    %rdx, %rax
    movsd   (%r11,%rax,8), %xmm3

    # D[i, j]
    movq    %rdi, %rax
    imulq   %rbp, %rax
    addq    %rdx, %rax
    leaq    (%r12,%rax,8), %rax
    movsd   (%rax), %xmm4

    # D = D * beta + tmp_ik * C_kj
    vmulsd  %xmm1, %xmm4, %xmm4  # D * beta
    vfmadd231sd %xmm2, %xmm3, %xmm4 # D = D + tmp_ik * C_kj

    movsd   %xmm4, (%rax)

    incq    %rdx
    jmp     .scalar_loop_j_2

.end_loop_j_2:
    incq    %rsi                # k++
    jmp     .loop_k_2

.end_loop_k_2:
    incq    %rdi                # i++
    jmp     .loop_i_2

.end_loop_i_2:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
