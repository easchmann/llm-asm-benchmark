.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into working registers
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    movq    %r8,  %rbx          # tmp
    # %r9 = A (already)
    movq    16(%rbp), %r10      # B
    movq    24(%rbp), %r11      # C
    movq    32(%rbp), %r8       # D

    # Save ni and C base for second loop
    movq    %r12, -56(%rbp)     # save ni
    movq    %r11, -48(%rbp)     # save C base

    # Broadcast alpha and beta
    vmovsd  %xmm0, %xmm6        # alpha
    vbroadcastsd %xmm6, %ymm3   # ymm3 = alpha
    vbroadcastsd %xmm1, %ymm4   # ymm4 = beta (xmm1 keeps beta)

    # Compute strides (multiply by 8)
    movq    %r14, %rsi
    salq    $3, %rsi            # stride_A = nk*8
    movq    %r13, %rdi
    salq    $3, %rdi            # stride_tmp = nj*8 (also stride_B)
    movq    %r15, %rdx
    salq    $3, %rdx            # stride_C = nl*8 (also stride_D)

    # Initialize row pointers for first multiplication
    movq    %r9,  %rax          # A_row = A base
    movq    %rbx, %rcx          # tmp_row = tmp base

    # First multiplication: tmp = alpha * A * B
.L_loop_i:
    # Zero tmp_row
    vxorpd  %ymm5, %ymm5, %ymm5
    xorq    %r9, %r9            # j index
.L_zero_vec:
    cmpq    %r13, %r9
    jge     .L_zero_rem
    vmovupd %ymm5, (%rcx,%r9,8)
    addq    $4, %r9
    jmp     .L_zero_vec
.L_zero_rem:
    cmpq    %r13, %r9
    jge     .L_zero_done
    vxorpd  %xmm5, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%r9,8)
    incq    %r9
    jmp     .L_zero_rem
.L_zero_done:

    # k loop
    movq    %r10, %r11          # B_row = B base
    xorq    %r9, %r9            # k counter
.L_loop_k:
    cmpq    %r14, %r9
    jge     .L_loop_k_done

    # Load A[i][k] and scale by alpha
    vmovsd  (%rax,%r9,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    # j loop (vectorized)
    xorq    %r10, %r10
.L_loop_j_vec:
    cmpq    %r13, %r10
    jge     .L_loop_j_rem
    vmovupd (%r11,%r10,8), %ymm1        # B vector
    vmovupd (%rcx,%r10,8), %ymm2        # tmp vector
    vfmadd231pd %ymm0, %ymm1, %ymm2     # tmp += a_scaled * B
    vmovupd %ymm2, (%rcx,%r10,8)
    addq    $4, %r10
    jmp     .L_loop_j_vec
.L_loop_j_rem:
    cmpq    %r13, %r10
    jge     .L_loop_j_done
    vmovsd  (%r11,%r10,8), %xmm1
    vmovsd  (%rcx,%r10,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r10,8)
    incq    %r10
    jmp     .L_loop_j_rem
.L_loop_j_done:

    incq    %r9
    addq    %rdi, %r11          # B_row += stride_B
    jmp     .L_loop_k
.L_loop_k_done:

    # Next row i
    addq    %rsi, %rax          # A_row += stride_A
    addq    %rdi, %rcx          # tmp_row += stride_tmp
    decq    %r12
    jnz     .L_loop_i

    # Second multiplication: D = beta * D + tmp * C
    # Reload ni and C base
    movq    -56(%rbp), %r12     # ni
    movq    -48(%rbp), %r8      # C base (now in r8)
    # Reload D base from stack argument
    movq    32(%rbp), %rcx      # D_row_ptr = D base
    movq    %rbx, %rax          # tmp_row_ptr = tmp base

.L_loop_i2:
    testq   %r12, %r12
    jz      .L_loop_i2_done

    xorq    %r9, %r9            # j_base
.L_loop_j_base:
    cmpq    %r15, %r9
    jge     .L_loop_j_base_done

    # Load D chunk and multiply by beta
    vmovupd (%rcx,%r9,8), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2     # ymm2 = beta * D_chunk

    # Initialize C_ptr = C_base + j_base*8
    leaq    (%r8,%r9,8), %r11

    # k loop
    xorq    %r10, %r10
.L_loop_k2:
    cmpq    %r13, %r10
    jge     .L_loop_k2_done
    vmovsd  (%rax,%r10,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmovupd (%r11), %ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm2
    incq    %r10
    addq    %rdx, %r11          # C_ptr += stride_C
    jmp     .L_loop_k2
.L_loop_k2_done:

    vmovupd %ymm2, (%rcx,%r9,8)
    addq    $4, %r9
    jmp     .L_loop_j_base
.L_loop_j_base_done:

    # Remainder columns (nl % 4)
.L_loop_j_rem:
    cmpq    %r15, %r9
    jge     .L_loop_j_rem_done
    vmovsd  (%rcx,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2     # xmm1 = beta
    leaq    (%r8,%r9,8), %r11       # C_ptr for this column
    xorq    %r10, %r10
.L_loop_k_rem:
    cmpq    %r13, %r10
    jge     .L_loop_k_rem_done
    vmovsd  (%rax,%r10,8), %xmm0    # tmp_val
    vmovsd  (%r11), %xmm3           # C[k][j]
    vmulsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    incq    %r10
    addq    %rdx, %r11
    jmp     .L_loop_k_rem
.L_loop_k_rem_done:
    vmovsd  %xmm2, (%rcx,%r9,8)
    incq    %r9
    jmp     .L_loop_j_rem
.L_loop_j_rem_done:

    # Next row i
    addq    %rdi, %rax          # tmp_row_ptr += stride_tmp
    addq    %rdx, %rcx          # D_row_ptr += stride_D
    decq    %r12
    jnz     .L_loop_i2

.L_loop_i2_done:

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
