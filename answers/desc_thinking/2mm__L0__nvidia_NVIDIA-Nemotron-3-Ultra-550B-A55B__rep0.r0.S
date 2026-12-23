.section .text
.globl mm2
.type mm2, @function
mm2:
    /* Load stack arguments (B, C, D) before pushing callee-saved registers */
    movq    8(%rsp), %r10          # B
    movq    16(%rsp), %r11         # C
    movq    24(%rsp), %r15         # D

    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move integer arguments to callee-saved registers */
    movq    %rdi, %r12             # ni -> r12
    movq    %rsi, %r13             # nj -> r13
    movq    %rdx, %r14             # nk -> r14
    movq    %rcx, %rbx             # nl -> rbx

    /* Pointers already in registers:
       r8 = tmp, r9 = A, r10 = B, r11 = C, r15 = D */

    /* Keep alpha in xmm0, beta in xmm1 (scalar) */
    /* We will broadcast when needed */

    /* Step 1: tmp = alpha * A * B */
    xorq    %rax, %rax             # i = 0
.L_loop_i_step1:
    cmpq    %rax, %r12
    jle     .L_end_i_step1         # if i >= ni, exit

    /* Compute base addresses for this i:
       base_A_i = A + i * nk
       base_tmp_i = tmp + i * nj */
    movq    %rax, %rsi
    imulq   %r14, %rsi             # rsi = i * nk
    leaq    (%r9, %rsi, 8), %rsi   # rsi = base_A_i (A + i*nk*8)

    movq    %rax, %rdi
    imulq   %r13, %rdi             # rdi = i * nj
    leaq    (%r8, %rdi, 8), %rdi   # rdi = base_tmp_i (tmp + i*nj*8)

    /* Zero tmp row (base_tmp_i, length nj) */
    xorq    %rcx, %rcx             # j = 0
    vxorpd  %ymm2, %ymm2, %ymm2    # zero vector
.L_zero_j:
    cmpq    %rcx, %r13
    jge     .L_zero_done
    vmovupd %ymm2, (%rdi, %rcx, 8)
    addq    $4, %rcx
    jmp     .L_zero_j
.L_zero_done:
    /* Handle remainder if nj not multiple of 4 */
    cmpq    %rcx, %r13
    je      .L_k_loop
.L_zero_scalar:
    vmovsd  %xmm2, (%rdi, %rcx, 8)
    incq    %rcx
    cmpq    %rcx, %r13
    jne     .L_zero_scalar

    /* Loop over k */
    xorq    %rdx, %rdx             # k = 0
.L_k_loop:
    cmpq    %rdx, %r14
    jge     .L_k_done

    /* Load A_ik = base_A_i[k] */
    vmovsd  (%rsi, %rdx, 8), %xmm3
    /* Multiply by alpha (xmm0) */
    vmulsd  %xmm0, %xmm3, %xmm3
    /* Broadcast to ymm3 */
    vbroadcastsd %xmm3, %ymm3

    /* base_B_k = B + k * nj */
    movq    %rdx, %rcx
    imulq   %r13, %rcx             # rcx = k * nj
    leaq    (%r10, %rcx, 8), %rcx  # rcx = base_B_k

    /* Vectorized inner loop over j (step 4) */
    xorq    %r9, %r9               # j = 0 (reuse r9 as j index)
.L_j_vec:
    leaq    (%r9, 4), %r8
    cmpq    %r8, %r13
    jl      .L_j_vec_body
    jmp     .L_j_scalar
.L_j_vec_body:
    /* Load tmp_vec */
    vmovupd (%rdi, %r9, 8), %ymm4
    /* Load B_vec */
    vmovupd (%rcx, %r9, 8), %ymm5
    /* tmp_vec += a * B_vec */
    vfmadd231pd %ymm3, %ymm5, %ymm4
    /* Store tmp_vec */
    vmovupd %ymm4, (%rdi, %r9, 8)
    addq    $4, %r9
    jmp     .L_j_vec

.L_j_scalar:
    /* Scalar cleanup for j */
    cmpq    %r9, %r13
    je      .L_j_done
    vmovsd  (%rdi, %r9, 8), %xmm4
    vmovsd  (%rcx, %r9, 8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi, %r9, 8)
    incq    %r9
    jmp     .L_j_scalar
.L_j_done:

    incq    %rdx                   # k++
    jmp     .L_k_loop
.L_k_done:

    incq    %rax                   # i++
    jmp     .L_loop_i_step1
.L_end_i_step1:

    /* Step 2: D = beta * D + tmp * C */
    xorq    %rax, %rax             # i = 0
.L_loop_i_step2:
    cmpq    %rax, %r12
    jle     .L_end_i_step2

    /* base_D_i = D + i * nl */
    movq    %rax, %rsi
    imulq   %rbx, %rsi             # rsi = i * nl
    leaq    (%r15, %rsi, 8), %rsi  # rsi = base_D_i

    /* base_tmp_i = tmp + i * nj */
    movq    %rax, %rdi
    imulq   %r13, %rdi             # rdi = i * nj
    leaq    (%r8, %rdi, 8), %rdi   # rdi = base_tmp_i

    /* Scale D row by beta */
    vbroadcastsd %xmm1, %ymm1      # broadcast beta (xmm1 -> ymm1)
    xorq    %rcx, %rcx             # j = 0
.L_scale_j_vec:
    leaq    (%rcx, 4), %rdx
    cmpq    %rdx, %rbx
    jl      .L_scale_j_vec_body
    jmp     .L_scale_j_scalar
.L_scale_j_vec_body:
    vmovupd (%rsi, %rcx, 8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi, %rcx, 8)
    addq    $4, %rcx
    jmp     .L_scale_j_vec
.L_scale_j_scalar:
    cmpq    %rcx, %rbx
    je      .L_scale_done
    vmovsd  (%rsi, %rcx, 8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi, %rcx, 8)
    incq    %rcx
    jmp     .L_scale_j_scalar
.L_scale_done:

    /* Loop over k for tmp * C */
    xorq    %rdx, %rdx             # k = 0
.L_k_loop2:
    cmpq    %rdx, %r13
    jge     .L_k_done2

    /* Load tmp_ik = base_tmp_i[k] */
    vmovsd  (%rdi, %rdx, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* base_C_k = C + k * nl */
    movq    %rdx, %rcx
    imulq   %rbx, %rcx             # rcx = k * nl
    leaq    (%r11, %rcx, 8), %rcx  # rcx = base_C_k

    /* Vectorized inner loop over j (step 4) */
    xorq    %r9, %r9               # j = 0
.L_j_vec2:
    leaq    (%r9, 4), %r8
    cmpq    %r8, %rbx
    jl      .L_j_vec2_body
    jmp     .L_j_scalar2
.L_j_vec2_body:
    vmovupd (%rsi, %r9, 8), %ymm4  # D_vec
    vmovupd (%rcx, %r9, 8), %ymm5  # C_vec
    vfmadd231pd %ymm3, %ymm5, %ymm4
    vmovupd %ymm4, (%rsi, %r9, 8)
    addq    $4, %r9
    jmp     .L_j_vec2
.L_j_scalar2:
    cmpq    %r9, %rbx
    je      .L_j_done2
    vmovsd  (%rsi, %r9, 8), %xmm4
    vmovsd  (%rcx, %r9, 8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi, %r9, 8)
    incq    %r9
    jmp     .L_j_scalar2
.L_j_done2:

    incq    %rdx                   # k++
    jmp     .L_k_loop2
.L_k_done2:

    incq    %rax                   # i++
    jmp     .L_loop_i_step2
.L_end_i_step2:

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    ret

.size mm2, .-mm2
