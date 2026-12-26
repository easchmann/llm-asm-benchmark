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

    # Reserve space for local variables (pointers and sizes)
    subq $64, %rsp

    # Save register arguments (first 6) to local slots
    movq %rdi, 0(%rsp)      # ni
    movq %rsi, 8(%rsp)      # nj
    movq %rdx, 16(%rsp)     # nk
    movq %rcx, 24(%rsp)     # nl
    movq %r8, 32(%rsp)      # nm
    movq %r9, 40(%rsp)      # E

    # Stack argument offsets after our pushes:
    #   before pushes: rsp+8 = return addr, rsp+16 = A, rsp+24 = B, ...
    # After 6 pushes: rsp+64 = return addr, rsp+72 = A, ...
    # After subq 64: rsp+64 = return addr, rsp+72 = A, rsp+80 = B, rsp+88 = F,
    #                                 rsp+96 = C, rsp+104 = D, rsp+112 = G
    movq 72(%rsp), %rax     # A
    movq %rax, 48(%rsp)
    movq 80(%rsp), %rax     # B
    movq %rax, 56(%rsp)
    movq 88(%rsp), %rax     # F
    movq %rax, 64(%rsp)     # 64 is in our local area (0-63); wait, need to be careful.
    # Actually we used up to 56, so we can place F at 64? But our local area is 0-63,
    # so we need to adjust. Let's redo layout more cleanly.
    
    # Better layout: we'll assign local slots:
    #   0 ni, 8 nj, 16 nk, 24 nl, 32 nm, 40 E, 48 A, 56 B, 64 F, 72 C, 80 D, 88 G
    # But we only reserved 64 bytes (0-63). Need more.
    # Let's allocate 96 bytes instead.

# Rewrite with correct allocation from scratch for clarity.
.text
.globl mm3
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $96, %rsp

    # After pushes and subq, stack pointer offset:
    # original rsp+8 = ret, rsp+16 = A
    # after 6 pushes (48 bytes): rsp+56 = ret, rsp+64 = A
    # after subq 96: rsp+152 = ret, rsp+160 = A  (since we went down by 96)
    # Actually let's just compute:
    # Entry: rsp0 = original rsp
    # After pushq x6: rsp = rsp0 - 48
    # After subq $96: rsp = rsp0 - 144
    # So retaddr at rsp+144, A at rsp+152, B at rsp+160, F at rsp+168,
    # C at rsp+176, D at rsp+184, G at rsp+192

    # Save register args
    movq %rdi, 0(%rsp)      # ni
    movq %rsi, 8(%rsp)      # nj
    movq %rdx, 16(%rsp)     # nk
    movq %rcx, 24(%rsp)     # nl
    movq %r8, 32(%rsp)      # nm
    movq %r9, 40(%rsp)      # E

    # Load stack args
    movq 152(%rsp), %rax    # A
    movq %rax, 48(%rsp)
    movq 160(%rsp), %rax    # B
    movq %rax, 56(%rsp)
    movq 168(%rsp), %rax    # F
    movq %rax, 64(%rsp)
    movq 176(%rsp), %rax    # C
    movq %rax, 72(%rsp)
    movq 184(%rsp), %rax    # D
    movq %rax, 80(%rsp)
    movq 192(%rsp), %rax    # G
    movq %rax, 88(%rsp)

    # ==================== Block 1: E = A * B ====================
    movq 0(%rsp), %rbx      # ni
    movq 8(%rsp), %rbp      # nj
    movq 16(%rsp), %r12     # nk
    movq 48(%rsp), %r13     # A
    movq 40(%rsp), %r14     # E

    xorq %r15, %r15         # i = 0
.L1_outer_i:
    cmpq %rbx, %r15
    jge .L1_done

    # E_row = E + i*nj*8
    movq %r15, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    movq %r14, %rsi
    addq %rax, %rsi         # rsi = E_row

    # Zero out E_row (vector + scalar)
    xorq %rcx, %rcx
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
        shlq $2, %rdi
        .L1_zero_loop:
            cmpq %rbp, %rdi
            jge .L1_zero_done
            movq $0, (%rsi,%rdi,8)
            incq %rdi
            jmp .L1_zero_loop
    .L1_zero_done:

    # k-loop
    xorq %r8, %r8           # k = 0
    .L1_k_loop:
        cmpq %r12, %r8
        jge .L1_k_done

        # a = A[i*nk + k]
        movq %r15, %rax
        imulq %r12, %rax
        addq %r8, %rax
        shlq $3, %rax
        vbroadcastsd (%r13,%rax,1), %ymm1

        # B_row = B + k*nj*8
        movq %r8, %rax
        imulq %rbp, %rax
        shlq $3, %rax
        movq 56(%rsp), %r9
        addq %rax, %r9      # r9 = B_row

        # Vector accumulate
        xorq %rcx, %rcx
        movq %rbp, %r10
        shrq $2, %r10       # nj_vec
        .L1_vec:
            cmpq %r10, %rcx
            jge .L1_vec_done
            vmovupd (%r9,%rcx,8), %ymm2
            vmulpd %ymm1, %ymm2, %ymm2
            vmovupd (%rsi,%rcx,8), %ymm0
            vaddpd %ymm2, %ymm0, %ymm0
            vmovupd %ymm0, (%rsi,%rcx,8)
            incq %rcx
            jmp .L1_vec
        .L1_vec_done:

        # Scalar tail
        shlq $2, %r10
        .L1_scalar:
            cmpq %rbp, %r10
            jge .L1_scalar_done
            movq %r8, %rax
            imulq %rbp, %rax
            addq %r10, %rax
            shlq $3, %rax
            movq 56(%rsp), %rdx
            movsd (%rdx,%rax,1), %xmm2   # B[k*nj+j]

            movq %r15, %rax
            imulq %r12, %rax
            addq %r8, %rax
            shlq $3, %rax
            movsd (%r13,%rax,1), %xmm1   # a
            mulsd %xmm2, %xmm1

            movq %r15, %rax
            imulq %rbp, %rax
            addq %r10, %rax
            shlq $3, %rax
            movq %r14, %rdx
            addsd (%rdx,%rax,1), %xmm1
            movsd %xmm1, (%rdx,%rax,1)
            incq %r10
            jmp .L1_scalar
        .L1_scalar_done:

        incq %r8
        jmp .L1_k_loop
    .L1_k_done:

    incq %r15
    jmp .L1_outer_i
.L1_done:

    # ==================== Block 2: F = C * D ====================
    movq 8(%rsp), %rbx      # nj
    movq 24(%rsp), %rbp     # nl
    movq 32(%rsp), %r12     # nm
    movq 72(%rsp), %r13     # C
    movq 80(%rsp), %r14     # D
    movq 64(%rsp), %r15     # F

    xorq %r8, %r8           # i = 0
.L2_outer_i:
    cmpq %rbx, %r8
    jge .L2_done

    # F_row = F + i*nl*8
    movq %r8, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    movq %r15, %rsi
    addq %rax, %rsi         # rsi = F_row

    # Zero out F_row
    xorq %rcx, %rcx
    .L2_zero:
        cmpq %rbp, %rcx
        jge .L2_zero_done
        movq $0, (%rsi,%rcx,8)
        incq %rcx
        jmp .L2_zero
    .L2_zero_done:

    # k-loop
    xorq %r9, %r9           # k = 0
    .L2_k_loop:
        cmpq %r12, %r9
        jge .L2_k_done

        # a = C[i*nm + k]
        movq %r8, %rax
        imulq %r12, %rax
        addq %r9, %rax
        shlq $3, %rax
        vbroadcastsd (%r13,%rax,1), %ymm1

        # D_row = D + k*nl*8
        movq %r9, %rax
        imulq %rbp, %rax
        shlq $3, %rax
        movq %r14, %rdi
        addq %rax, %rdi

        # Vector accumulate
        xorq %rcx, %rcx
        movq %rbp, %r10
        shrq $2, %r10
        .L2_vec:
            cmpq %r10, %rcx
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
        shlq $2, %r10
        .L2_scalar:
            cmpq %rbp, %r10
            jge .L2_scalar_done
            movq %r9, %rax
            imulq %rbp, %rax
            addq %r10, %rax
            shlq $3, %rax
            movsd (%r14,%rax,1), %xmm2   # D[k*nl+j]

            movq %r8, %rax
            imulq %r12, %rax
            addq %r9, %rax
            shlq $3, %rax
            movsd (%r13,%rax,1), %xmm1   # C[i*nm+k]
            mulsd %xmm2, %xmm1

            movq %r8, %rax
            imulq %rbp, %rax
            addq %r10, %rax
            shlq $3, %rax
            movq %r15, %rdx
            addsd (%rdx,%rax,1), %xmm1
            movsd %xmm1, (%rdx,%rax,1)
            incq %r10
            jmp .L2_scalar
        .L2_scalar_done:

        incq %r9
        jmp .L2_k_loop
    .L2_k_done:

    incq %r8
    jmp .L2_outer_i
.L2_done:

    # ==================== Block 3: G = E * F ====================
    movq 0(%rsp), %rbx      # ni
    movq 8(%rsp), %rbp      # nj
    movq 24(%rsp), %r12     # nl
    movq 40(%rsp), %r13     # E
    movq 64(%rsp), %r14     # F
    movq 88(%rsp), %r15     # G

    xorq %r8, %r8           # i = 0
.L3_outer_i:
    cmpq %rbx, %r8
    jge .L3_done

    # G_row = G + i*nl*8
    movq %r8, %rax
    imulq %r12, %rax
    shlq $3, %rax
    movq %r15, %rsi
    addq %rax, %rsi         # rsi = G_row

    # Zero out G_row
    xorq %rcx, %rcx
    .L3_zero:
        cmpq %r12, %rcx
        jge .L3_zero_done
        movq $0, (%rsi,%rcx,8)
        incq %rcx
        jmp .L3_zero
    .L3_zero_done:

    # k-loop
    xorq %r9, %r9           # k = 0
    .L3_k_loop:
        cmpq %rbp, %r9
        jge .L3_k_done

        # a = E[i*nj + k]
        movq %r8, %rax
        imulq %rbp, %rax
        addq %r9, %rax
        shlq $3, %rax
        vbroadcastsd (%r13,%rax,1), %ymm1

        # F_row = F + k*nl*8
        movq %r9, %rax
        imulq %r12, %rax
        shlq $3, %rax
        movq %r14, %rdi
        addq %rax, %rdi

        # Vector accumulate
        xorq %rcx, %rcx
        movq %r12, %r10
        shrq $2, %r10
        .L3_vec:
            cmpq %r10, %rcx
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
        shlq $2, %r10
        .L3_scalar:
            cmpq %r12, %r10
            jge .L3_scalar_done
            movq %r9, %rax
            imulq %r12, %rax
            addq %r10, %rax
            shlq $3, %rax
            movsd (%r14,%rax,1), %xmm2   # F[k*nl+j]

            movq %r8, %rax
            imulq %rbp, %rax
            addq %r9, %rax
            shlq $3, %rax
            movsd (%r13,%rax,1), %xmm1   # E[i*nj+k]
            mulsd %xmm2, %xmm1

            movq %r8, %rax
            imulq %r12, %rax
            addq %r10, %rax
            shlq $3, %rax
            movq %r15, %rdx
            addsd (%rdx,%rax,1), %xmm1
            movsd %xmm1, (%rdx,%rax,1)
            incq %r10
            jmp .L3_scalar
        .L3_scalar_done:

        incq %r9
        jmp .L3_k_loop
    .L3_k_done:

    incq %r8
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
