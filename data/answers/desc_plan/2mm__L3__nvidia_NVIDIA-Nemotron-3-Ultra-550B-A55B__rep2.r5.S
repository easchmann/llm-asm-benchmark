.section .text
.globl mm2
.type mm2, @function
mm2:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers, set up frame pointer
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp            # frame pointer
    subq    $8, %rsp              # align stack to 16 bytes

    # ------------------------------------------------------------
    # Load stack arguments (7th, 8th, 9th)
    # ------------------------------------------------------------
    movq    56(%rbp), %rsi        # B
    movq    64(%rbp), %rdi        # C
    movq    72(%rbp), %rdx        # D

    # ------------------------------------------------------------
    # Save arguments to persistent registers
    # ------------------------------------------------------------
    movq    %rdi, %rbx            # ni  -> rbx
    movq    %rsi, %r12            # nj  -> r12 (temporary, will move to rbp)
    movq    %rdx, %r13            # nk  -> r13
    movq    %rcx, %r14            # nl  -> r14
    movq    %r8,  %r15            # tmp -> r15
    movq    %r9,  %r11            # A   -> r11

    # Now rsi, rdi, rdx hold B, C, D respectively (from stack loads above)
    # But we overwrote rsi, rdi, rdx? Actually we loaded B into rsi, C into rdi, D into rdx.
    # So now: rsi = B, rdi = C, rdx = D.

    # ------------------------------------------------------------
    # Allocate locals (32 bytes) on stack
    # ------------------------------------------------------------
    subq    $32, %rsp
    # Locals layout (relative to rsp):
    # [rsp]       = D_base
    # [rsp+8]     = nj_vec
    # [rsp+16]    = nl_vec
    # [rsp+24]    = spill_i_nk8

    movq    %rdx, (%rsp)          # save D_base

    # Precompute nj8, nj_vec, nl8, nl_vec
    movq    %r12, %rbp            # nj -> rbp (callee-saved, now holds nj)
    leaq    (%rbp,%rbp,8), %rax   # nj*8
    movq    %rax, %r8             # r8 = nj8 (step1), later reused
    movq    %rbp, %rax
    andq    $-4, %rax
    movq    %rax, 8(%rsp)         # nj_vec

    movq    %r14, %r12            # nl -> r12 (free in step1, used in step2)
    leaq    (%r12,%r12,8), %rax   # nl*8
    movq    %rax, %r9             # r9 = nl8 (step2)
    movq    %r12, %rax
    andq    $-4, %rax
    movq    %rax, 16(%rsp)        # nl_vec

    # Broadcast constants
    vbroadcastsd %xmm0, %ymm2     # ymm2 = alpha
    vbroadcastsd %xmm1, %ymm3     # ymm3 = beta
    vxorpd      %ymm0, %ymm0, %ymm0   # ymm0 = zero

    # ------------------------------------------------------------
    # Step 1: tmp = alpha * A * B   (tmp: ni x nj)
    # Registers:
    #   rbx = ni, rbp = nj, r13 = nk, r11 = A, rsi = B, r15 = tmp
    #   r8 = nj8, [rsp+8] = nj_vec
    #   r10 = i, r11 = k, rax = j (vector), rcx = tmp_row, rdx = B_row
    # ------------------------------------------------------------
    xorq    %r10, %r10            # i = 0
.L_i_loop1:
    # Compute A_row = A + i * nk * 8
    movq    %r10, %rax
    imulq   %r13, %rax            # i * nk
    salq    $3, %rax              # *8
    addq    %r11, %rax            # rax = A_row
    movq    %rax, 24(%rsp)        # spill i*nk8

    # Compute tmp_row = tmp + i * nj * 8
    movq    %r10, %rcx
    imulq   %rbp, %rcx            # i * nj
    salq    $3, %rcx
    addq    %r15, %rcx            # rcx = tmp_row

    # Zero tmp_row[0:nj]
    xorq    %rax, %rax            # j = 0
.L_zero_vec1:
    cmpq    8(%rsp), %rax         # nj_vec
    jge     .L_zero_sca1
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .L_zero_vec1
.L_zero_sca1:
    cmpq    %rbp, %rax            # nj
    jge     .L_k_loop_init1
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .L_zero_sca1

.L_k_loop_init1:
    xorq    %r11, %r11            # k = 0
.L_k_loop1:
    # Load A[i,k] and compute alpha * A[i,k] in ymm1
    movq    24(%rsp), %rax        # restore i*nk8
    vmovsd  (%rax,%r11,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1   # ymm1 = alpha * A[i,k]

    # B_row = B + k * nj8
    movq    %r11, %rdx
    imulq   %r8, %rdx             # k * nj8
    addq    %rsi, %rdx            # rdx = B_row

    # Inner loop over j (vector)
    xorq    %rax, %rax            # j = 0
.L_j_vec_loop1:
    cmpq    8(%rsp), %rax         # nj_vec
    jge     .L_j_sca_loop1
    vmovupd (%rcx,%rax,8), %ymm4
    vfmadd231pd (%rdx,%rax,8), %ymm1, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .L_j_vec_loop1

.L_j_sca_loop1:
    cmpq    %rbp, %rax            # nj
    jge     .L_k_inc1
    vmovsd  (%rcx,%rax,8), %xmm4
    vfmadd231sd (%rdx,%rax,8), %xmm1, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .L_j_sca_loop1

.L_k_inc1:
    incq    %r11
    cmpq    %r13, %r11            # nk
    jl      .L_k_loop1

    incq    %r10
    cmpq    %rbx, %r10            # ni
    jl      .L_i_loop1

    # ------------------------------------------------------------
    # Step 2: D = beta * D + tmp * C   (D: ni x nl)
    # Registers:
    #   rbx = ni, rbp = nj, r13 = nl (we'll move nl to r13), r15 = tmp, rdi = C, [rsp] = D_base
    #   r9 = nl8, [rsp+16] = nl_vec, r8 = nj8 (recomputed)
    #   r10 = i, r11 = j, r12 = l (vector), rax = D_row, rcx = tmp_row, rdx = C_row
    # ------------------------------------------------------------
    movq    (%rsp), %rsi          # reload D_base into rsi
    movq    %r14, %r13            # nl -> r13 (since r14 is tmp, r13 was nk, now free)
    # r9 already holds nl8, [rsp+16] = nl_vec
    # Recompute nj8 = nj*8 (rbp = nj)
    leaq    (%rbp,%rbp,8), %r8    # nj8

    xorq    %r10, %r10            # i = 0
.L_i_loop2:
    # D_row = D + i * nl8
    movq    %r10, %rax
    imulq   %r9, %rax             # i * nl8
    addq    %rsi, %rax            # rax = D_row

    # tmp_row = tmp + i * nj8
    movq    %r10, %rcx
    imulq   %r8, %rcx             # i * nj8
    addq    %r15, %rcx            # rcx = tmp_row

    # Scale D_row by beta
    xorq    %r12, %r12            # l = 0
.L_scale_vec:
    cmpq    16(%rsp), %r12        # nl_vec
    jge     .L_scale_sca
    vmovupd (%rax,%r12,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%rax,%r12,8)
    addq    $4, %r12
    jmp     .L_scale_vec
.L_scale_sca:
    cmpq    %r13, %r12            # nl
    jge     .L_j_loop_init2
    vmovsd  (%rax,%r12,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1   # xmm3 holds beta (broadcasted to ymm3, but low 64 bits are beta)
    vmovsd  %xmm1, (%rax,%r12,8)
    incq    %r12
    jmp     .L_scale_sca

.L_j_loop_init2:
    xorq    %r11, %r11            # j = 0
.L_j_loop2:
    # Load t = tmp_row[j]
    vmovsd  (%rcx,%r11,8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    # C_row = C + j * nl8
    movq    %r11, %rdx
    imulq   %r9, %rdx             # j * nl8
    addq    %rdi, %rdx            # rdx = C_row

    # Inner loop over l (vector)
    xorq    %r12, %r12            # l = 0
.L_l_vec_loop2:
    cmpq    16(%rsp), %r12        # nl_vec
    jge     .L_l_sca_loop2
    vmovupd (%rax,%r12,8), %ymm0
    vfmadd231pd (%rdx,%r12,8), %ymm5, %ymm0
    vmovupd %ymm0, (%rax,%r12,8)
    addq    $4, %r12
    jmp     .L_l_vec_loop2

.L_l_sca_loop2:
    cmpq    %r13, %r12            # nl
    jge     .L_j_inc2
    vmovsd  (%rax,%r12,8), %xmm0
    vfmadd231sd (%rdx,%r12,8), %xmm5, %xmm0
    vmovsd  %xmm0, (%rax,%r12,8)
    incq    %r12
    jmp     .L_l_sca_loop2

.L_j_inc2:
    incq    %r11
    cmpq    %rbp, %r11            # nj
    jl      .L_j_loop2

    incq    %r10
    cmpq    %rbx, %r10            # ni
    jl      .L_i_loop2

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper
    addq    $32, %rsp             # deallocate locals
    addq    $8, %rsp              # undo alignment
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
