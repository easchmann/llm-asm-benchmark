.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move integer arguments to preserved registers
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl

    # Move floating-point arguments (alpha in xmm0, beta in xmm1)
    vmovapd %xmm0, %xmm2      # alpha
    vmovapd %xmm1, %xmm3      # beta

    # Move pointer arguments
    movq    %r8, %rbx         # tmp
    movq    %r9, %rbp         # A

    # Load remaining pointers from stack (B, C, D)
    movq    56(%rsp), %r10    # B
    movq    64(%rsp), %r11    # C
    movq    72(%rsp), %rdi    # D

    # ------------------------------------------------------------------
    # Zero tmp matrix (ni x nj)
    # ------------------------------------------------------------------
    vxorpd  %ymm4, %ymm4, %ymm4        # zero vector
    movq    %r12, %rcx                 # i = ni
    movq    %rbx, %rdx                 # tmp pointer
.L_zero_i_loop:
    testq   %rcx, %rcx
    jz      .L_zero_done
    movq    %r13, %rax                 # j = nj
    movq    %rdx, %rsi                 # row pointer
.L_zero_j_vec:
    cmpq    $4, %rax
    jl      .L_zero_j_scalar
    vmovupd %ymm4, (%rsi)
    addq    $32, %rsi
    subq    $4, %rax
    jmp     .L_zero_j_vec
.L_zero_j_scalar:
    testq   %rax, %rax
    jz      .L_zero_row_done
    movq    $0, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jmp     .L_zero_j_scalar
.L_zero_row_done:
    leaq    (%rdx,%r13,8), %rdx        # advance to next row (nj * 8 bytes)
    decq    %rcx
    jnz     .L_zero_i_loop
.L_zero_done:

    # ------------------------------------------------------------------
    # First multiplication: tmp = alpha * A * B
    # Save B, C, D bases because we will overwrite their registers
    # ------------------------------------------------------------------
    pushq   %r10                # save B
    pushq   %r11                # save C
    pushq   %rdi                # save D

    # Registers:
    # %r12 = ni, %r13 = nj, %r14 = nk
    # %rbp = A, %rbx = tmp, 24(%rsp) = B, 16(%rsp) = C, 8(%rsp) = D
    # %rcx = ni counter, %rsi = i index
    # %rdx = A_row, %rdi = tmp_row, %r8 = k, %r9 = j counter
    # %r10 = B_row, %r11 = tmp_vec_ptr

    movq    %r12, %rcx                # ni counter
    xorq    %rsi, %rsi                # i index = 0
.L_mm1_i_loop:
    testq   %rcx, %rcx
    jz      .L_mm1_i_done

    # A_row = A + i * nk * 8
    movq    %rbp, %rdx
    movq    %rsi, %rax
    imulq   %r14, %rax
    leaq    (%rdx,%rax,8), %rdx

    # tmp_row = tmp + i * nj * 8
    movq    %rbx, %rdi
    movq    %rsi, %rax
    imulq   %r13, %rax
    leaq    (%rdi,%rax,8), %rdi

    # k loop
    xorq    %r8, %r8                  # k = 0
.L_mm1_k_loop:
    cmpq    %r14, %r8
    jge     .L_mm1_k_done

    # Load a = A[A_row + k*8], compute a*alpha, broadcast
    vmovsd  (%rdx,%r8,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    # B_row = B + k * nj * 8
    movq    24(%rsp), %r10            # B base
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%r10,%rax,8), %r10       # B_row in %r10

    # tmp_row in %r11
    movq    %rdi, %r11
    movq    %r13, %r9                 # j counter

    # Vectorized j loop (use ymm5 for tmp to avoid overwriting alpha in ymm2)
.L_mm1_j_vec:
    cmpq    $4, %r9
    jl      .L_mm1_j_scalar
    vmovupd (%r10), %ymm1
    vmovupd (%r11), %ymm5
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5
    vmovupd %ymm5, (%r11)
    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %r9
    jmp     .L_mm1_j_vec
.L_mm1_j_scalar:
    testq   %r9, %r9
    jz      .L_mm1_j_done
    vmovsd  (%r10), %xmm1
    vmovsd  (%r11), %xmm5
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %r9
    jmp     .L_mm1_j_scalar
.L_mm1_j_done:

    incq    %r8
    jmp     .L_mm1_k_loop
.L_mm1_k_done:

    incq    %rsi
    decq    %rcx
    jmp     .L_mm1_i_loop
.L_mm1_i_done:

    # Restore B, C, D
    popq    %rdi
    popq    %r11
    popq    %r10

    # ------------------------------------------------------------------
    # Second multiplication: D = beta * D + tmp * C
    # ------------------------------------------------------------------
    # Registers:
    # %r12 = ni, %r13 = nj, %r15 = nl
    # %rbx = tmp, %r11 = C, %rdi = D
    # %rcx = ni counter, %rsi = i index
    # %r8 = D_row, %r9 = tmp_row, %rax = l index, %rdx = j index
    # %r10 = C base (loaded from stack), %r11 = C_row
    pushq   %r11                # save C base
    # Broadcast beta to ymm3
    vbroadcastsd %xmm3, %ymm3

    movq    %r12, %rcx                # ni counter
    xorq    %rsi, %rsi                # i index = 0
.L_mm2_i_loop:
    testq   %rcx, %rcx
    jz      .L_mm2_i_done

    # D_row = D + i * nl * 8
    movq    %rdi, %r8                 # D base
    movq    %rsi, %rax
    imulq   %r15, %rax
    leaq    (%r8,%rax,8), %r8         # %r8 = D_row

    # tmp_row = tmp + i * nj * 8
    movq    %rbx, %r9
    movq    %rsi, %rax
    imulq   %r13, %rax
    leaq    (%r9,%rax,8), %r9         # %r9 = tmp_row

    # l loop (vectorized by 4)
    xorq    %rax, %rax                # l = 0
.L_mm2_l_vec_loop:
    cmpq    %r15, %rax
    jge     .L_mm2_l_scalar_loop

    # Load D_vec = D[D_row + l], scale by beta
    vmovupd (%r8,%rax,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0       # %ymm0 = beta * D_vec

    # j loop
    xorq    %rdx, %rdx                # j = 0
.L_mm2_j_loop:
    cmpq    %r13, %rdx
    jge     .L_mm2_j_done

    # tmp_val = tmp[tmp_row + j]
    vmovsd  (%r9,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # C_vec = C + j * nl * 8 + l
    movq    8(%rsp), %r10             # C base (saved)
    movq    %rdx, %r11
    imulq   %r15, %r11
    leaq    (%r10,%r11,8), %r11       # C_row for this j
    vmovupd (%r11,%rax,8), %ymm2      # C_vec

    # D_vec += tmp_val * C_vec
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rdx
    jmp     .L_mm2_j_loop
.L_mm2_j_done:

    # Store D_vec
    vmovupd %ymm0, (%r8,%rax,8)

    addq    $4, %rax
    jmp     .L_mm2_l_vec_loop

.L_mm2_l_scalar_loop:
    cmpq    %r15, %rax
    jge     .L_mm2_i_next

    # Scalar version for remaining l
    vmovsd  (%r8,%rax,8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0       # beta * D

    xorq    %rdx, %rdx                # j = 0
.L_mm2_j_scalar_loop:
    cmpq    %r13, %rdx
    jge     .L_mm2_j_scalar_done

    vmovsd  (%r9,%rdx,8), %xmm1       # tmp_val
    movq    8(%rsp), %r10             # C base
    movq    %rdx, %r11
    imulq   %r15, %r11
    leaq    (%r10,%r11,8), %r11
    vmovsd  (%r11,%rax,8), %xmm2      # C_val

    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    jmp     .L_mm2_j_scalar_loop
.L_mm2_j_scalar_done:

    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .L_mm2_l_scalar_loop

.L_mm2_i_next:
    incq    %rsi
    decq    %rcx
    jmp     .L_mm2_i_loop
.L_mm2_i_done:

    popq    %r11                # restore C base

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
