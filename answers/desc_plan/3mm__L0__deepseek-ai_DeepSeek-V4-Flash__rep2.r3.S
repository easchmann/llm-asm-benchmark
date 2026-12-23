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

    movq 48(%rsp), %r13     # A

    xorq %r14, %r14         # i = 0
.L1_outer_i:
    cmpq %rbx, %r14
    jge .L1_done

    # Compute E_row = E + i*nj*8
    movq %r14, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    movq 40(%rsp), %rsi
    addq %rax, %rsi         # rsi = E_row

    # Zero out E_row (vector + scalar)
    xorq %rcx, %rcx         # j = 0
    movq %rbp, %rdi
    shrq $2, %rdi           # nj_vec = nj / 4
    .L1_zero_vec:
        cmpq %rdi, %rcx
        jge .L1_zero_scalar
        vxorpd %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%rcx,8)
        incq %rcx
        jmp .L1_zero_vec
    .L1_zero_scalar:
        shlq $2, %rdi       # nj_vec*4
        .L1_zero_loop:
            cmpq %rbp, %rdi
            jge .L1_zero_done
            movq $0, (%rsi,%rdi,8)
            incq %rdi
            jmp .L1_zero_loop
    .L1_zero_done:

    # k-loop: for k = 0 to nk-1
    xorq %r15, %r15         # k = 0
    .L1_k_loop:
        cmpq %r12, %r15
        jge .L1_k_done

        # Load a = A[i*nk + k]
        movq %r14, %rax
        imulq %r12, %rax    # i*nk
        addq %r15, %rax     # i*nk + k
        shlq $3, %rax
        vbroadcastsd (%r13,%rax,1), %ymm1   # broadcast a

        # B_row = B + k*nj*8
        movq %r15, %rax
        imulq %rbp, %rax    # k*nj
        shlq $3, %rax
        movq 56(%rsp), %r9
        addq %rax, %r9      # r9 = B_row

        # Vector accumulation over j (nj/4 chunks)
        xorq %rcx, %rcx     # j_vec = 0
        movq %rbp, %r8
        shrq $2, %r8        # nj_vec
        .L1_vec_accum:
            cmpq %r8, %rcx
            jge .L1_vec_done
            vmovupd (%r9,%rcx,8), %ymm2
            vmulpd %ymm1, %ymm2, %ymm2
            vmovupd (%rsi,%rcx,8), %ymm0
            vaddpd %ymm2, %ymm0, %ymm0
            vmovupd %ymm0, (%rsi,%rcx,8)
            incq %rcx
            jmp .L1_vec_accum
        .L1_vec_done:

        # Scalar tail
        shlq $2, %r8
        .L1_scalar_tail:
            cmpq %rbp, %r8
            jge .L1_scalar_done
            # E[i*nj + j] += a * B[k*nj + j]
            movq %r15, %rax
            imulq %rbp, %rax    # k*nj
            addq %r8, %rax      # k*nj + j
            shlq $3, %rax
            movq 56(%rsp), %rdx
            movsd (%rdx,%rax,1), %xmm2  # B[k*nj+j]

            movq %r14, %rax
            imulq %r12, %rax    # i*nk
            addq %r15, %rax     # i*nk + k
            shlq $3, %rax
            movsd (%r13,%rax,1), %xmm1  # a
            mulsd %xmm2, %xmm1          # a * B

            movq %r14, %rax
            imulq %rbp, %rax    # i*nj
            addq %r8, %rax      # i*nj + j
            shlq $3, %rax
            movq 40(%rsp), %rdx
            addsd (%rdx,%rax,1), %xmm1
            movsd %xmm1, (%rdx,%rax,1)
            incq %r8
            jmp .L1_scalar_tail
        .L1_scalar_done:

        incq %r15
        jmp .L1_k_loop
    .L1_k_done:

    incq %r14
    jmp .L1_outer_i
.L1_done:

    # ============================================================
    # Block 2: Compute F (nj×nl) = C (nj×nm) * D (nm×nl)
    # ============================================================
    movq 8(%rsp), %rbp      # nj
    movq 24(%rsp), %r13     # nl
    movq 32(%rsp), %r12     # nm

    movq 72(%rsp), %r14     # C
    movq 80(%rsp), %r15     # D

    xorq %rbx, %rbx         # i = 0
.L2_outer_i:
    cmpq %rbp, %rbx
    jge .L2_done

    # F_row = F + i*nl*8
    movq %rbx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    movq 64(%rsp), %rsi
    addq %rax, %rsi         # rsi = F_row

    # Zero out F_row
    xorq %rcx, %rcx
    .L2_zero:
        cmpq %r13, %rcx
        jge .L2_zero_done
        movq $0, (%rsi,%rcx,8)
        incq %rcx
        jmp .L2_zero
    .L2_zero_done:

    # k-loop: for k = 0 to nm-1
    xorq %r9, %r9           # k = 0
    .L2_k_loop:
        cmpq %r12, %r9
        jge .L2_k_done

        # a = C[i*nm + k]
        movq %rbx, %rax
        imulq %r12, %rax
        addq %r9, %rax
        shlq $3, %rax
        vbroadcastsd (%r14,%rax,1), %ymm1

        # D_row = D + k*nl*8
        movq %r9, %rax
        imulq %r13, %rax
        shlq $3, %rax
        movq %r15, %rdi
        addq %rax, %rdi     # rdi = D_row

        # Vector accumulation
        xorq %rcx, %rcx
        movq %r13, %r8
        shrq $2, %r8        # nl_vec
        .L2_vec:
            cmpq %r8, %rcx
            jge .L2_vec_done
            vmovupd (%rdi,%rcx,8), %ymm2
            vmulpd %ymm1, %ymm2, %ymm2
            vmovupd (%rsi,%rcx,8), %ymm0
            vaddpd %ymm2, %ymm0, %ymm0
            vmovupd %ymm0, (%rsi,%rcx,8)
            incq %rcx
            jmp .L2_vec
        .L2_vec_done:

        # Scalar tail
        shlq $2, %r8
        .L2_scalar:
            cmpq %r13, %r8
            jge .L2_scalar_done
            # F[i*nl + j] += C[i*nm+k] * D[k*nl + j]
            movq %r9, %rax
            imulq %r13, %rax
            addq %r8, %rax
            shlq $3, %rax
            movsd (%r15,%rax,1), %xmm2  # D[k*nl+j]

            movq %rbx, %rax
            imulq %r12, %rax
            addq %r9, %rax
            shlq $3, %rax
            movsd (%r14,%rax,1), %xmm1  # C[i*nm+k]
            mulsd %xmm2, %xmm1

            movq %rbx, %rax
            imulq %r13, %rax
            addq %r8, %rax
            shlq $3, %rax
            movq 64(%rsp), %rdx
            addsd (%rdx,%rax,1), %xmm1
            movsd %xmm1, (%rdx,%rax,1)
            incq %r8
            jmp .L2_scalar
        .L2_scalar_done:

        incq %r9
        jmp .L2_k_loop
    .L2_k_done:

    incq %rbx
    jmp .L2_outer_i
.L2_done:

    # ============================================================
    # Block 3: Compute G (ni×nl) = E (ni×nj) * F (nj×nl)
    # ============================================================
    movq 0(%rsp), %rbx      # ni
    movq 8(%rsp), %rbp      # nj
    movq 24(%rsp), %r13     # nl

    movq 40(%rsp), %r14     # E
    movq 64(%rsp), %r15     # F
    movq 88(%rsp), %r12     # G

    xorq %r9, %r9           # i = 0
.L3_outer_i:
    cmpq %rbx, %r9
    jge .L3_done

    # G_row = G + i*nl*8
    movq %r9, %rax
    imulq %r13, %rax
    shlq $3, %rax
    movq %r12, %rsi
    addq %rax, %rsi         # rsi = G_row

    # Zero out G_row
    xorq %rcx, %rcx
    .L3_zero:
        cmpq %r13, %rcx
        jge .L3_zero_done
        movq $0, (%rsi,%rcx,8)
        incq %rcx
        jmp .L3_zero
    .L3_zero_done:

    # k-loop: for k = 0 to nj-1
    xorq %r8, %r8           # k = 0
    .L3_k_loop:
        cmpq %rbp, %r8
        jge .L3_k_done

        # a = E[i*nj + k]
        movq %r9, %rax
        imulq %rbp, %rax
        addq %r8, %rax
        shlq $3, %rax
        vbroadcastsd (%r14,%rax,1), %ymm1

        # F_row = F + k*nl*8
        movq %r8, %rax
        imulq %r13, %rax
        shlq $3, %rax
        movq %r15, %rdi
        addq %rax, %rdi     # rdi = F_row

        # Vector accumulation
        xorq %rcx, %rcx
        movq %r13, %rdx
        shrq $2, %rdx
        .L3_vec:
            cmpq %rdx, %rcx
            jge .L3_vec_done
            vmovupd (%rdi,%rcx,8), %ymm2
            vmulpd %ymm1, %ymm2, %ymm2
            vmovupd (%rsi,%rcx,8), %ymm0
            vaddpd %ymm2, %ymm0, %ymm0
            vmovupd %ymm0, (%rsi,%rcx,8)
            incq %rcx
            jmp .L3_vec
        .L3_vec_done:

        # Scalar tail
        shlq $2, %rdx
        .L3_scalar:
            cmpq %r13, %rdx
            jge .L3_scalar_done
            # G[i*nl + j] += E[i*nj+k] * F[k*nl + j]
            movq %r8, %rax
            imulq %r13, %rax
            addq %rdx, %rax
            shlq $3, %rax
            movsd (%r15,%rax,1), %xmm2  # F[k*nl+j]

            movq %r9, %rax
            imulq %rbp, %rax
            addq %r8, %rax
            shlq $3, %rax
            movsd (%r14,%rax,1), %xmm1  # E[i*nj+k]
            mulsd %xmm2, %xmm1

            movq %r9, %rax
            imulq %r13, %rax
            addq %rdx, %rax
            shlq $3, %rax
            movq %r12, %rcx
            addsd (%rcx,%rax,1), %xmm1
            movsd %xmm1, (%rcx,%rax,1)
            incq %rdx
            jmp .L3_scalar
        .L3_scalar_done:

        incq %r8
        jmp .L3_k_loop
    .L3_k_done:

    incq %r9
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
