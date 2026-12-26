.text
.globl mm3
mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Allocate local storage for pointers and sizes
    # Layout after push:
    #   %rsp        -> local area
    #   16(%rsp)    -> saved rbx
    #   24(%rsp)    -> saved rbp
    #   32(%rsp)    -> saved r12
    #   40(%rsp)    -> saved r13
    #   48(%rsp)    -> saved r14
    #   56(%rsp)    -> saved r15
    #   64(%rsp)    -> return address
    # Original arguments were at:
    #   72(%rsp)    -> A
    #   80(%rsp)    -> B
    #   88(%rsp)    -> F
    #   96(%rsp)    -> C
    #  104(%rsp)    -> D
    #  112(%rsp)    -> G

    # Save register arguments and stack pointers to local variables
    movq %rdi, 0(%rsp)      # ni
    movq %rsi, 8(%rsp)      # nj
    movq %rdx, 16(%rsp)     # nk
    movq %rcx, 24(%rsp)     # nl
    movq %r8, 32(%rsp)      # nm
    movq %r9, 40(%rsp)      # E

    movq 72(%rsp), %rax     # A
    movq %rax, 48(%rsp)
    movq 80(%rsp), %rax     # B
    movq %rax, 56(%rsp)
    movq 88(%rsp), %rax     # F
    movq %rax, 64(%rsp)
    movq 96(%rsp), %rax     # C
    movq %rax, 72(%rsp)
    movq 104(%rsp), %rax    # D
    movq %rax, 80(%rsp)
    movq 112(%rsp), %rax    # G
    movq %rax, 88(%rsp)

    # ============================================================
    # Block 1: Compute E (ni×nj) = A (ni×nk) * B (nk×nj)
    # ============================================================
    movq 0(%rsp), %rbx      # ni
    movq 8(%rsp), %rbp      # nj
    movq 16(%rsp), %r12     # nk

    movq 40(%rsp), %rax     # E
    movq 48(%rsp), %rbx     # A (use rbx for A now, will restore later if needed)

    xorl %r13d, %r13d       # i = 0
.L1_outer_i:
    cmpq %rbx, %r13d        # while i < ni
    jge .L1_done

    # Compute row offsets
    movq %r13, %rax         # i
    imulq %rbp, %rax        # i * nj
    leaq (%rax,%rax,1), %rcx # i*nj * 2? No, need *8 for double
    leaq 0(,%rax,8), %rdx   # i*nj * 8
    movq 40(%rsp), %rsi     # E
    addq %rdx, %rsi         # E_row = E + i*nj*8

    # Zero out E_row vector + scalar
    xorl %ecx, %ecx         # j = 0
    movq %rbp, %rdi         # nj
    shrq $2, %rdi           # nj_vec = nj / 4
    .L1_zero_vec:
        cmpq %rcx, %rdi
        jle .L1_zero_scalar
        vxorpd %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%rcx,8)
        incl %ecx
        cmpq %rdi, %rcx
        jl .L1_zero_vec
    .L1_zero_scalar:
        shlq $2, %rdi       # nj_vec*4
        .L1_zero_tail:
            cmpq %rdi, %rdi
            # Actually, use rcx as j counter from zero
            # Already did above, need to loop over remaining
            movq %rdi, %rcx # j = nj_vec*4
            .L1_zero_loop:
                cmpq %rbp, %rcx
                jge .L1_zero_done
                movq $0, (%rsi,%rcx,8)
                incq %rcx
                jmp .L1_zero_loop
    .L1_zero_done:

    # Now compute: for k in 0..nk-1
    xorl %r14d, %r14d       # k = 0
    .L1_k_loop:
        cmpq %r12, %r14d
        jge .L1_k_done

        # Load a = A[i*nk + k]
        movq %r13, %rax         # i
        imulq %r12, %rax        # i*nk
        addq %r14, %rax         # i*nk + k
        movq %rax, %rdx
        shlq $3, %rdx           # *8
        movq 48(%rsp), %rcx     # A
        addq %rdx, %rcx
        vbroadcastsd (%rcx), %ymm1   # ymm1 = a broadcast

        # B_row = B + k*nj
        movq %r14, %rax         # k
        imulq %rbp, %rax        # k*nj
        shlq $3, %rax           # *8
        movq 56(%rsp), %rcx     # B
        addq %rax, %rcx         # rcx = B_row

        # Vector accumulation over j
        xorl %edi, %edi         # j_vec = 0
        movq %rbp, %r8          # nj
        shrq $2, %r8            # nj_vec
        .L1_vec_accum:
            cmpq %r8, %rdi
            jge .L1_vec_done
            vmovupd (%rcx,%rdi,8), %ymm2   # load 4 B
            vmulpd %ymm1, %ymm2, %ymm2     # a * B
            vmovupd (%rsi,%rdi,8), %ymm0   # load current E
            vaddpd %ymm2, %ymm0, %ymm0     # E += a*B
            vmovupd %ymm0, (%rsi,%rdi,8)   # store back
            incl %edi
            jmp .L1_vec_accum
        .L1_vec_done:

        # Scalar tail over j
        shlq $2, %r8            # nj_vec*4
        movq %r8, %rdi          # j = nj_vec*4
        .L1_scalar_tail:
            cmpq %rbp, %rdi
            jge .L1_scalar_done
            # E[i*nj + j] += a * B[k*nj + j]
            movq %r14, %rax         # k
            imulq %rbp, %rax        # k*nj
            addq %rdi, %rax         # k*nj + j
            shlq $3, %rax           # *8
            movq 56(%rsp), %rcx     # B
            movsd (%rcx,%rax,1), %xmm2  # load B scalar
            vmovddup %xmm1, %xmm3   # broadcast lower 64 bits (but ymm1 has full)
            # Actually use scalar multiply
            movq %r14, %rax         # k
            imulq %r12, %rax        # i*nk? no, need i*nk+k
            movq %r13, %rcx
            imulq %r12, %rcx
            addq %rax, %rcx         # i*nk + k
            shlq $3, %rcx
            movq 48(%rsp), %rdx     # A
            movsd (%rdx,%rcx,1), %xmm1  # load a scalar
            mulsd %xmm1, %xmm2       # a * B
            movq %r13, %rax         # i
            imulq %rbp, %rax        # i*nj
            addq %rdi, %rax         # i*nj + j
            shlq $3, %rax
            movq 40(%rsp), %rcx     # E
            addsd (%rcx,%rax,1), %xmm2
            movsd %xmm2, (%rcx,%rax,1)
            incq %rdi
            jmp .L1_scalar_tail
        .L1_scalar_done:

        incq %r14
        jmp .L1_k_loop
    .L1_k_done:

    incq %r13
    jmp .L1_outer_i
.L1_done:

    # ============================================================
    # Block 2: Compute F (nj×nl) = C (nj×nm) * D (nm×nl)
    # ============================================================
    # Get nj, nl, nm from stack
    movq 8(%rsp), %rbp      # nj
    movq 24(%rsp), %r13     # nl
    movq 32(%rsp), %r12     # nm

    movq 72(%rsp), %rax     # C
    movq 80(%rsp), %rcx     # D
    movq 64(%rsp), %rdx     # F

    xorl %r14d, %r14d       # i = 0
.L2_outer_i:
    cmpq %rbp, %r14d        # i < nj
    jge .L2_done

    # F_row = F + i*nl
    movq %r14, %rax
    imulq %r13, %rax        # i*nl
    shlq $3, %rax
    addq %rdx, %rax         # rsi = F_row

    # Zero out F_row
    xorl %ecx, %ecx
    movq %r13, %rdi
    .L2_zero:
        cmpq %rdi, %rcx
        jge .L2_zero_done
        movq $0, (%rax,%rcx,8)
        incq %rcx
        jmp .L2_zero
    .L2_zero_done:

    xorl %r15d, %r15d       # k = 0
    .L2_k_loop:
        cmpq %r12, %r15d
        jge .L2_k_done

        # a = C[i*nm + k]
        movq %r14, %rbx
        imulq %r12, %rbx
        addq %r15, %rbx     # i*nm + k
        shlq $3, %rbx
        movq 72(%rsp), %rbp # C
        vbroadcastsd (%rbp,%rbx,1), %ymm1

        # D_row = D + k*nl
        movq %r15, %rbx
        imulq %r13, %rbx    # k*nl
        shlq $3, %rbx
        movq 80(%rsp), %rbp # D
        addq %rbx, %rbp     # rbp = D_row

        # Vector accumulation over j (0..nl-1)
        xorl %ecx, %ecx
        movq %r13, %rdi
        shrq $2, %rdi       # nl_vec = nl/4
        .L2_vec:
            cmpq %rdi, %rcx
            jge .L2_vec_done
            vmovupd (%rbp,%rcx,8), %ymm2
            vmulpd %ymm1, %ymm2, %ymm2
            vmovupd (%rax,%rcx,8), %ymm0
            vaddpd %ymm2, %ymm0, %ymm0
            vmovupd %ymm0, (%rax,%rcx,8)
            incl %ecx
            jmp .L2_vec
        .L2_vec_done:

        # Scalar tail
        shlq $2, %rdi
        .L2_scalar:
            cmpq %r13, %rdi
            jge .L2_scalar_done
            # compute scalar
            movq %r15, %rbx
            imulq %r13, %rbx
            addq %rdi, %rbx
            shlq $3, %rbx
            movq 80(%rsp), %rbp
            movsd (%rbp,%rbx,1), %xmm2
            movq %r14, %rbx
            imulq %r12, %rbx
            addq %r15, %rbx
            shlq $3, %rbx
            movq 72(%rsp), %rbp
            movsd (%rbp,%rbx,1), %xmm1
            mulsd %xmm2, %xmm1
            movq %r14, %rbx
            imulq %r13, %rbx
            addq %rdi, %rbx
            shlq $3, %rbx
            addsd (%rax,%rbx,1), %xmm1
            movsd %xmm1, (%rax,%rbx,1)
            incq %rdi
            jmp .L2_scalar
        .L2_scalar_done:

        incq %r15
        jmp .L2_k_loop
    .L2_k_done:

    incq %r14
    jmp .L2_outer_i
.L2_done:

    # ============================================================
    # Block 3: Compute G (ni×nl) = E (ni×nj) * F (nj×nl)
    # ============================================================
    movq 0(%rsp), %rbx      # ni
    movq 8(%rsp), %rbp      # nj
    movq 24(%rsp), %r13     # nl

    movq 40(%rsp), %rax     # E
    movq 64(%rsp), %rcx     # F
    movq 88(%rsp), %rdx     # G

    xorl %r14d, %r14d       # i = 0
.L3_outer_i:
    cmpq %rbx, %r14d
    jge .L3_done

    # G_row = G + i*nl
    movq %r14, %rsi
    imulq %r13, %rsi
    shlq $3, %rsi
    addq %rdx, %rsi

    # Zero G_row
    xorl %ecx, %ecx
    .L3_zero:
        cmpq %r13, %rcx
        jge .L3_zero_done
        movq $0, (%rsi,%rcx,8)
        incq %rcx
        jmp .L3_zero
    .L3_zero_done:

    xorl %r15d, %r15d       # k = 0
    .L3_k_loop:
        cmpq %rbp, %r15d
        jge .L3_k_done

        # a = E[i*nj + k]
        movq %r14, %rbx
        imulq %rbp, %rbx
        addq %r15, %rbx
        shlq $3, %rbx
        movq 40(%rsp), %rdi # E
        vbroadcastsd (%rdi,%rbx,1), %ymm1

        # F_row = F + k*nl
        movq %r15, %rbx
        imulq %r13, %rbx
        shlq $3, %rbx
        movq 64(%rsp), %rdi # F
        addq %rbx, %rdi

        # Vector accumulation
        xorl %ecx, %ecx
        movq %r13, %r8
        shrq $2, %r8
        .L3_vec:
            cmpq %r8, %rcx
            jge .L3_vec_done
            vmovupd (%rdi,%rcx,8), %ymm2
            vmulpd %ymm1, %ymm2, %ymm2
            vmovupd (%rsi,%rcx,8), %ymm0
            vaddpd %ymm2, %ymm0, %ymm0
            vmovupd %ymm0, (%rsi,%rcx,8)
            incl %ecx
            jmp .L3_vec
        .L3_vec_done:

        # Scalar tail
        shlq $2, %r8
        .L3_scalar:
            cmpq %r13, %r8
            jge .L3_scalar_done
            # scalar: G[i*nl+j] += E[i*nj+k]*F[k*nl+j]
            movq %r15, %rbx
            imulq %r13, %rbx
            addq %r8, %rbx
            shlq $3, %rbx
            movq 64(%rsp), %rdi
            movsd (%rdi,%rbx,1), %xmm2
            movq %r14, %rbx
            imulq %rbp, %rbx
            addq %r15, %rbx
            shlq $3, %rbx
            movq 40(%rsp), %rdi
            movsd (%rdi,%rbx,1), %xmm1
            mulsd %xmm2, %xmm1
            movq %r14, %rbx
            imulq %r13, %rbx
            addq %r8, %rbx
            shlq $3, %rbx
            addsd (%rsi,%rbx,1), %xmm1
            movsd %xmm1, (%rsi,%rbx,1)
            incq %r8
            jmp .L3_scalar
        .L3_scalar_done:

        incq %r15
        jmp .L3_k_loop
    .L3_k_done:

    incq %r14
    jmp .L3_outer_i
.L3_done:

    # Epilogue
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
