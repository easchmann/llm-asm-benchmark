.section .text
.globl mm2
.type mm2, @function
mm2:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack argument B (only needed in Step 1) */
    movq    56(%rsp), %rbp           # B

    /* Move integer register arguments to callee-saved registers */
    movq    %rdi, %r12               # ni -> r12
    movq    %rsi, %r13               # nj -> r13
    movq    %rdx, %r14               # nk -> r14
    movq    %rcx, %r15               # nl -> r15

    /* Pointers: tmp in r8, A in r9. Move A to rbx. */
    movq    %r9, %rbx                # A -> rbx
    /* tmp stays in r8 */
    /* alpha in xmm0, beta in xmm1 */

    /* ============================================================
       Step 1: tmp = alpha * A * B
       ============================================================ */
    xorq    %rax, %rax               # i = 0
.L_i_loop1:
    cmpq    %r12, %rax               # compare i with ni
    jge     .L_end_i_loop1

    /* base_A_i = A + i * nk */
    movq    %rax, %rsi
    imulq   %r14, %rsi               # rsi = i * nk
    leaq    (%rbx, %rsi, 8), %rsi    # rsi = A + i*nk*8

    /* base_tmp_i = tmp + i * nj */
    movq    %rax, %rdi
    imulq   %r13, %rdi               # rdi = i * nj
    leaq    (%r8, %rdi, 8), %rdi     # rdi = tmp + i*nj*8

    /* Zero tmp row (length nj) */
    xorq    %rcx, %rcx               # j = 0
    vxorpd  %ymm2, %ymm2, %ymm2      # zero vector
.L_zero_vec1:
    leaq    (%rcx, 4), %r10          # r10 = j + 4
    cmpq    %r10, %r13               # if j+4 <= nj
    jle     .L_zero_vec1_body
    jmp     .L_zero_scalar1
.L_zero_vec1_body:
    vmovupd %ymm2, (%rdi, %rcx, 8)
    addq    $4, %rcx
    jmp     .L_zero_vec1
.L_zero_scalar1:
    cmpq    %rcx, %r13
    je      .L_zero_done1
    vmovsd  %xmm2, (%rdi, %rcx, 8)
    incq    %rcx
    jmp     .L_zero_scalar1
.L_zero_done1:

    /* Loop over k */
    xorq    %rcx, %rcx               # k = 0
.L_k_loop1:
    cmpq    %r14, %rcx               # compare k with nk
    jge     .L_k_done1

    /* Load A_ik = base_A_i[k] */
    vmovsd  (%rsi, %rcx, 8), %xmm3
    /* Multiply by alpha (xmm0) */
    vmulsd  %xmm0, %xmm3, %xmm3
    /* Broadcast to ymm3 */
    vbroadcastsd %xmm3, %ymm3

    /* base_B_k = B + k * nj */
    movq    %rcx, %r9
    imulq   %r13, %r9                # r9 = k * nj
    leaq    (%rbp, %r9, 8), %r9      # r9 = B + k*nj*8

    /* Vectorized inner loop over j (step 4) */
    xorq    %rdx, %rdx               # j = 0
.L_j_vec1:
    leaq    (%rdx, 4), %r10          # r10 = j + 4
    cmpq    %r10, %r13               # if j+4 <= nj
    jle     .L_j_vec1_body
    jmp     .L_j_scalar1
.L_j_vec1_body:
    vmovupd (%rdi, %rdx, 8), %ymm4   # tmp_vec
    vmovupd (%r9, %rdx, 8), %ymm5    # B_vec
    vfmadd231pd %ymm3, %ymm5, %ymm4  # tmp_vec += a * B_vec
    vmovupd %ymm4, (%rdi, %rdx, 8)
    addq    $4, %rdx
    jmp     .L_j_vec1
.L_j_scalar1:
    cmpq    %rdx, %r13
    je      .L_j_done1
    vmovsd  (%rdi, %rdx, 8), %xmm4
    vmovsd  (%r9, %rdx, 8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi, %rdx, 8)
    incq    %rdx
    jmp     .L_j_scalar1
.L_j_done1:

    incq    %rcx                     # k++
    jmp     .L_k_loop1
.L_k_done1:

    incq    %rax                     # i++
    jmp     .L_i_loop1
.L_end_i_loop1:

    /* ============================================================
       Step 2: D = beta * D + tmp * C
       ============================================================ */
    /* Load C and D from stack (offsets after 6 pushes) */
    movq    64(%rsp), %r10           # C
    movq    72(%rsp), %r11           # D

    xorq    %rax, %rax               # i = 0
.L_i_loop2:
    cmpq    %r12, %rax
    jge     .L_end_i_loop2

    /* base_D_i = D + i * nl */
    movq    %rax, %rsi
    imulq   %r15, %rsi               # rsi = i * nl
    leaq    (%r11, %rsi, 8), %rsi    # rsi = D + i*nl*8

    /* base_tmp_i = tmp + i * nj */
    movq    %rax, %rdi
    imulq   %r13, %rdi               # rdi = i * nj
    leaq    (%r8, %rdi, 8), %rdi     # rdi = tmp + i*nj*8

    /* Scale D row by beta */
    vbroadcastsd %xmm1, %ymm1        # broadcast beta to ymm1
    xorq    %rcx, %rcx               # j = 0
.L_scale_vec2:
    leaq    (%rcx, 4), %rbx          # rbx = j + 4 (RBX free in Step 2)
    cmpq    %rbx, %r15               # if j+4 <= nl
    jle     .L_scale_vec2_body
    jmp     .L_scale_scalar2
.L_scale_vec2_body:
    vmovupd (%rsi, %rcx, 8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi, %rcx, 8)
    addq    $4, %rcx
    jmp     .L_scale_vec2
.L_scale_scalar2:
    cmpq    %rcx, %r15
    je      .L_scale_done2
    vmovsd  (%rsi, %rcx, 8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi, %rcx, 8)
    incq    %rcx
    jmp     .L_scale_scalar2
.L_scale_done2:

    /* Loop over k (0 .. nj-1) */
    xorq    %rcx, %rcx               # k = 0
.L_k_loop2:
    cmpq    %r13, %rcx
    jge     .L_k_done2

    /* Load tmp_ik = base_tmp_i[k] */
    vmovsd  (%rdi, %rcx, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    /* base_C_k = C + k * nl */
    movq    %rcx, %r9
    imulq   %r15, %r9                # r9 = k * nl
    leaq    (%r10, %r9, 8), %r9      # r9 = C + k*nl*8

    /* Vectorized inner loop over j (step 4) */
    xorq    %rdx, %rdx               # j = 0
.L_j_vec2:
    leaq    (%rdx, 4), %rbx          # rbx = j + 4
    cmpq    %rbx, %r15               # if j+4 <= nl
    jle     .L_j_vec2_body
    jmp     .L_j_scalar2
.L_j_vec2_body:
    vmovupd (%rsi, %rdx, 8), %ymm4   # D_vec
    vmovupd (%r9, %rdx, 8), %ymm5    # C_vec
    vfmadd231pd %ymm3, %ymm5, %ymm4  # D_vec += tmp_ik * C_vec
    vmovupd %ymm4, (%rsi, %rdx, 8)
    addq    $4, %rdx
    jmp     .L_j_vec2
.L_j_scalar2:
    cmpq    %rdx, %r15
    je      .L_j_done2
    vmovsd  (%rsi, %rdx, 8), %xmm4
    vmovsd  (%r9, %rdx, 8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi, %rdx, 8)
    incq    %rdx
    jmp     .L_j_scalar2
.L_j_done2:

    incq    %rcx                     # k++
    jmp     .L_k_loop2
.L_k_done2:

    incq    %rax                     # i++
    jmp     .L_i_loop2
.L_end_i_loop2:

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    ret

.size mm2, .-mm2
