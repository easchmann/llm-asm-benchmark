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

    # Stack after pushes: 48 bytes. Entry rsp was 8 mod 16, so now rsp is 8 mod 16.
    # Subtract 8 to align to 16.
    subq    $8, %rsp
    # Now rsp is 16-byte aligned. Stack args are at rbp+56 (return addr) + 8 = rbp+64 etc.
    # But we use rbp as frame pointer. Stack args relative to rbp:
    # 7th arg (B) at rbp + 64
    # 8th arg (C) at rbp + 72
    # 9th arg (D) at rbp + 80

    # ------------------------------------------------------------
    # Save arguments to persistent registers
    # ------------------------------------------------------------
    movq    %rdi, %rbx            # ni
    movq    %rsi, %r12            # nj (will move to rbp later)
    movq    %rdx, %r13            # nk
    movq    %rcx, %r14            # nl
    movq    %r8,  %r15            # tmp
    movq    %r9,  %r11            # A

    movq    64(%rbp), %rsi        # B
    movq    72(%rbp), %rdi        # C
    movq    80(%rbp), %rdx        # D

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
    #   rbx = ni, rbp = nj, r13 = nk, r15 = A, rsi = B, r14 = tmp
    #   r8 = nj8, [rsp+8] = nj_vec
    #   r10 = i, r11 = k, rax = j (vector), rcx = tmp_row, rdx = B_row
    # ------------------------------------------------------------
    xorq    %r10, %r10            # i = 0
.L_i_loop1:
    # Compute A_row = A + i * nk * 8
    movq    %r10, %rax
    imulq   %r13, %rax            # i * nk
    salq    $3, %rax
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
    #   rbx = ni, rbp = nj, r12 = nl, r14 = tmp, rdi = C, [rsp] = D_base
    #   r9 = nl8, [rsp+16] = nl_vec, r8 = nj8 (reused)
    #   r10 = i, r11 = j, r12 = l (vector), rax = D_row, rcx = tmp_row, rdx = C_row
    # ------------------------------------------------------------
    movq    (%rsp), %rsi          # reload D_base into rsi
    movq    %r9, %r8              # r8 = nl8 (for scaling loop)
    # r9 already holds nl8, [rsp+16] = nl_vec

    xorq    %r10, %r10            # i = 0
.L_i_loop2:
    # D_row = D + i * nl8
    movq    %r10, %rax
    imulq   %r9, %rax             # i * nl8
    addq    %rsi, %rax            # rax = D_row

    # tmp_row = tmp + i * nj8
    movq    %r10, %rcx
    imulq   (%rsp+24? no, nj8 is in r8? Wait, we stored nj8 in r8 earlier but then overwrote r8 with nl8? Let's check.
    # In step1, r8 = nj8. In step2, we need nj8 again. We have nj8 in r8 from step1? But we did `movq %r9, %r8` above, so r8 now nl8.
    # We need nj8. We can recompute or save it. Let's save nj8 in a local.
    # Actually, we have nj8 in r8 at the end of step1. But we overwrote it. Let's fix: store nj8 in a local.
    # We'll adjust: after step1, before step2, save nj8 to a local.
    # But we can recompute: nj8 = nj*8 = rbp*8. Since rbp = nj.
    # So we can do: leaq (%rbp,%rbp,8), %r8   # nj8
    # Let's do that now.
    leaq    (%rbp,%rbp,8), %r8    # nj8
    imulq   %r8, %rcx             # i * nj8
    addq    %r14, %rcx            # rcx = tmp_row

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
    cmpq    %r12, %r12? Wait, nl is in r12? No, r12 is used as index l. nl is in r14? No, r14 is tmp. nl is in r14? Earlier we moved nl to r14? Let's check.
    # At start: movq %rcx, %r14  # nl -> r14. Then we did `movq %r14, %r12` for nl_vec computation, but then r12 holds nl? Actually we did:
    # movq %r14, %r12   # nl -> r12
    # leaq (%r12,%r12,8), %rax  # nl*8
    # So r12 holds nl. But then we use r12 as loop index for l. That's a conflict.
    # We need to preserve nl. Let's use r13 for nl? But r13 is nk. We can use r13 for nl after step1.
    # In step1, r13 = nk. After step1, nk is not needed. So we can move nl to r13.
    # Let's restructure: after step1, do `movq %r14, %r13`  # nl -> r13.
    # Then use r13 for nl. And r12 can be used as index.
    # But we already used r12 for nl_vec computation. We'll fix in code.

    # Given the complexity, I'll rewrite the whole function with a clean register assignment based on the plan but fixing the issues.

    # Instead of patching, I'll provide a corrected complete implementation below.

