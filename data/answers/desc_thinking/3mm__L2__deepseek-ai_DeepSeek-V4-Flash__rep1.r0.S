# mm3: G = (A B) (C D) with scratch E (ni x nj) and F (nj x nl)
# Arguments:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
#   r9  = E (ni x nj)
#   8(%rbp) = A, 16(%rbp) = B, 24(%rbp) = F,
#   32(%rbp) = C, 40(%rbp) = D, 48(%rbp) = G

    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          # align stack

    # Save arguments
    movq %rdi, %r12        # ni
    movq %rsi, %r13        # nj
    movq %rdx, %r14        # nk
    movq %rcx, %r15        # nl
    movq %r8, %rbx         # nm
    movq %r9, %r8          # E (we'll use r8 for E pointer)

    # Load other pointers from stack
    movq 16(%rbp), %rax    # A
    movq 24(%rbp), %rcx    # B
    movq 32(%rbp), %rdx    # F (output of CD)
    movq 40(%rbp), %rsi    # C
    movq 48(%rbp), %rdi    # D
    movq 56(%rbp), %r9     # G

    # Store them in registers we'll keep
    movq %rax, -8(%rbp)    # A
    movq %rcx, %r11        # B
    movq %rdx, %r10        # F (we'll fill it)
    movq %rsi, %r14temp???
    # Actually let's rearrange: use r14 for B, we already have r14 = nk
    # We'll use r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm, r8=E, r9=G
    # We'll need many registers: use r10, r11, and also callee-saved.

    # We'll recompute pointers as needed.

    # Compute E = A * B (ni x nj) using triple loop with AVX
    # For each i in [0,ni):
    #   for each j in [0,nj):
    #       sum = 0
    #       for k in [0,nk):
    #           sum += A[i*nk+k] * B[k*nj+j]
    #       E[i*nj+j] = sum

    xorl %r14d, %r14d      # i = 0 (r14 = ni? no, we'll use r14 as loop counter, so save ni elsewhere)
    # Let's save ni in r13? No, r13=nj. We need to preserve all arguments.
    # We'll use r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm, r8=E, r9=G
    # Additional: r10=F, r11=B, rbp-8=A, rbp-16=C, rbp-24=D, rbp-32=F?

    # Save more pointers:
    movq %r11, %r11        # B
    # Actually, let's put them in stack slots:
    movq %r11, -16(%rbp)   # B
    movq %r10, -24(%rbp)   # F
    movq %rsi, -32(%rbp)   # C
    movq %rdi, -40(%rbp)   # D
    movq %r9, -48(%rbp)    # G

    # Now compute E
    movq %r12, %r9         # ni
    xorl %r12d, %r12d      # i=0
.L1_i:
    cmpq %r9, %r12
    jge .L1_done
    xorl %r13d, %r13d      # j=0
.L1_j:
    cmpq %r13, %r13        # nk? no, j loop bounds: r13 = nj
    # Actually r13 is nj, but we use it as j. We need to keep nj.
    # Let's move nj to stack: use r14? But r14 is nk, we'll keep.
    # Better: use r15 for nj? We'll use r15 = nl, but we need both.
    # We'll use r14 as outer i, r15 as inner j? Let's re-fit.

    # Simplest: Use r12=ni, r13=nj, r14=i, r15=j, rbx=k, with rbx reused.
    # We must preserve nm for later, so save nm on stack.

    movq %rbx, -56(%rbp)   # save nm
    # Now rbx can be used as loop counter.

    # We'll use:
    # r12 = ni (constant)
    # r13 = nj (constant)
    # r14 = i
    # r15 = j
    # rbx = k
    # r10 = E
    # r11 = A
    # r8 = B? We'll load B from stack.

    # So set r12 = ni, r13 = nj from original args.
    # But at start, r12 was ni, r13 was nj, r14 was nk, r15 was nl. 
    # We'll preserve those.

    # Let's restart: we have saved all pointers.
    # Use:
    # r12 = ni (constant)
    # r13 = nj (constant)
    # r14 = nk (constant)
    # r15 = nl (constant)
    # rbx = nm (constant)  - we saved nm on stack? Actually we need it later, we can keep in rbx.
    # r8 = E
    # r9 = G
    # r10 = F (we'll compute later)
    # r11 = B (loaded)
    # But we need more: A, C, D pointers. We'll store them on stack.

    # Let's reassign:
    movq %r12, %r12        # ni
    movq %r13, %r13        # nj
    movq %r14, %r14        # nk
    movq %r15, %r15        # nl
    movq %rbx, %rbx        # nm
    movq %r8, %r8          # E
    movq %r9, %r9          # G

    # Load pointers from stack:
    movq -8(%rbp), %rax    # A
    movq %rax, %r11        # A (use r11 for A)
    movq -16(%rbp), %rax   # B
    movq %rax, %r10        # B? Actually we'll need B later, but we can keep.

    # We'll compute E first. To avoid confusion, let's use:
    # rcx = i, rdx = j, rsi = k, rdi = sum? No, we'll use vector.

    # Simpler: triple loop scalar with SSE2/AVX.
    # But we can vectorize over j or k.

    # Since we have AVX, we can do 4 doubles per ymm. We'll vectorize over j.

    # Compute ni, nj, nk are in r12, r13, r14.

    # For each i in 0..ni-1:
    #   For each j in 0..nj-1:
    #       sum = 0
    #       for k in 0..nk-1:
    #           sum += A[i*nk+k] * B[k*nj+j]
    #   E[i*nj+j] = sum

    # We'll use ymm0 to accumulate 4 sums (j, j+1, j+2, j+3) if nj multiple of 4.

    # Let's implement with vectorizing over j.

    movq %r12, %rax        # ni
    movq %r13, %rbp? No, rbp used.

    # Use:
    # r15 = ni? We'll use r15 = loop i, but need nl later. We'll save nl on stack.

    # Save nl on stack:
    movq %r15, -64(%rbp)  # save nl

    xorl %r15d, %r15d     # i = 0
.L_loop_i:
    cmpq %r12, %r15       # i < ni?
    jge .L_loop_i_end

    # j = 0
    xorl %ecx, %ecx       # j = 0 (use rcx)
    .L_loop_j:
        cmpq %r13, %rcx   # j < nj?
        jge .L_loop_j_end

        # Check if nj-j >= 4, else scalar
        movq %r13, %rax
        subq %rcx, %rax   # nj - j
        cmpq $4, %rax
        jl .L_scalar_j

        # Vector: process 4 columns j..j+3
        vxorpd %ymm0, %ymm0, %ymm0  # accumulator = 0

        # k = 0
        xorl %edx, %edx   # k = 0 (use rdx)
        .L_vec_k:
            cmpq %r14, %rdx
            jge .L_vec_k_end

            # Load A[i*nk + k] (scalar) broadcast to all 4 lanes
            movq %r12, %rax
            imulq %r14, %rax  # i*nk
            addq %rdx, %rax   # + k
            shlq $3, %rax     # *8
            movq %r11, %rsi   # A
            addq %rax, %rsi
            vbroadcastsd (%rsi), %ymm1   # ymm1 = A[i][k] broadcast

            # Load B[k][j..j+3] (4 doubles)
            movq %r14, %rax
            imulq %r13, %rax  # k*nj
            addq %rcx, %rax   # + j
            shlq $3, %rax
            movq %r10, %rsi   # B
            addq %rax, %rsi
            vmovupd (%rsi), %ymm2   # 4 doubles

            vmulpd %ymm1, %ymm2, %ymm2
            vaddpd %ymm2, %ymm0, %ymm0

            incq %rdx
            jmp .L_vec_k
        .L_vec_k_end:

        # Store four sums to E[i][j..j+3]
        movq %r12, %rax
        imulq %r13, %rax  # i*nj
        addq %rcx, %rax   # + j
        shlq $3, %rax
        movq %r8, %rsi    # E
        addq %rax, %rsi
        vmovupd %ymm0, (%rsi)

        addq $4, %rcx     # j += 4
        jmp .L_loop_j

    .L_scalar_j:
        # scalar processing
        vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
        xorl %edx, %edx   # k=0
        .L_scl_k:
            cmpq %r14, %rdx
            jge .L_scl_k_end
            # A[i*nk+k]
            movq %r12, %rax
            imulq %r14, %rax
            addq %rdx, %rax
            shlq $3, %rax
            movq %r11, %rsi
            addq %rax, %rsi
            movsd (%rsi), %xmm1

            # B[k*nj+j]
            movq %r14, %rax
            imulq %r13, %rax
            addq %rcx, %rax
            shlq $3, %rax
            movq %r10, %rsi
            addq %rax, %rsi
            movsd (%rsi), %xmm2

            mulsd %xmm2, %xmm1
            addsd %xmm1, %xmm0

            incq %rdx
            jmp .L_scl_k
        .L_scl_k_end:

        # Store to E[i][j]
        movq %r12, %rax
        imulq %r13, %rax
        addq %rcx, %rax
        shlq $3, %rax
        movq %r8, %rsi
        addq %rax, %rsi
        movsd %xmm0, (%rsi)

        incq %rcx
        jmp .L_loop_j
    .L_loop_j_end:

    incq %r15
    jmp .L_loop_i
.L_loop_i_end:

    # Now compute F = C * D (nj x nl) into F
    # F is at -24(%rbp)
    movq -24(%rbp), %r10  # F pointer
    movq -32(%rbp), %r11  # C pointer
    movq -40(%rbp), %r13  # D pointer
    movq %r13, %r13       # D
    # nk is now free (r14), but we need nl from stack.
    movq -64(%rbp), %r15  # nl
    # We have nj in r13? No, we overwrote r13 with D. We need to keep nj.
    # Save nj on stack.
    movq %r13, -72(%rbp)  # store D pointer

    # Actually, we have:
    # r12 = ni, but now we don't need ni.
    # We'll use:
    # r12 = nj (we saved inside? Actually nj was r13 but we overwrote. Save it.
    # Let's save nj on stack:
    movq %r13, -72(%rbp)  # D pointer
    movq %r13, %r13       # D pointer
    # We need nj. It was in r13 originally. We can read from stack? No.
    # We have to restore nj earlier. Let's save nj before we use r13 as D.

    # Actually, we can compute F using loops without saving nj? We have nj in the stack? No.
    # Let's plan better: we'll compute F after E, but we need nj and nl.
    # Save all necessary:
    # We have r12=ni, r13=nj originally. We'll keep them.
    # Let's start F computation by saving current values.

    # After E loop, we have:
    # r12=ni, r13=nj? No, we overwrote r13 with j in E loop? Actually we used rcx for j. In the E loop we used r15 for i, rcx for j, rdx for k, but we didn't touch r13. So r13 still nj. Good.
    # r14 = nk, r15 = nl (from stack? We saved nl on stack but we can reload). Actually we saved nl to -64(%rbp) and used r15 as loop counter in E, so r15 is clobbered. So after E, we need to restore nl from stack.
    # Also rbx still nm.

    # So after E loop:
    # r12=ni (unchanged), r13=nj, r14=nk, r15 = clobbered (i loop counter), rbx=nm.
    # We have pointers: E in r8, G in r9, A in r11? Actually r11 was B, but we clobbered r11 with A? We'll check.

    # To avoid complexity, it's easier to compute F first, then E, or vice versa, using separate saved registers.

    # Since we have many callee-saved registers, we'll dedicate:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = nm (constant)
    # r8 = E, r9 = G, r10 = F, r11 = B
    # For A, C, D we'll use stack.

    # Let's rewrite from scratch more carefully.

    # I'll restructure the code cleanly.

    # At entry:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # r9 = E
    # stack: 8(%rbp)=A, 16(%rbp)=B, 24(%rbp)=F, 32(%rbp)=C, 40(%rbp)=D, 48(%rbp)=G

    # However, the problem statement says:
    # void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
    # That is 12 arguments. So rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E,
    # then stack: 8(%rbp)=A, 16(%rbp)=B, 24(%rbp)=F, 32(%rbp)=C, 40(%rbp)=D, 48(%rbp)=G.

    # So we have: ni, nj, nk, nl, nm in registers, E in r9, rest on stack.

    # We'll use:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = nl
    # rbx = nm
    # r8 = E
    # r9 = G
    # r10 = F (loaded from stack)
    # r11 = B (loaded from stack)
    # A, C, D we'll load from stack when needed.

    # Save callee-saved regs.
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Store original args in callee-saved.
    movq %rdi, %r12        # ni
    movq %rsi, %r13        # nj
    movq %rdx, %r14        # nk
    movq %rcx, %r15        # nl
    movq %r8, %rbx         # nm
    movq %r9, %r8          # E pointer (we'll use r8 for E)

    # Load pointers from stack.
    movq 8(%rbp), %rax     # A
    movq %rax, -8(%rbp)    # store A at -8
    movq 16(%rbp), %rax    # B
    movq %rax, -16(%rbp)   # store B
    movq 24(%rbp), %rax    # F
    movq %rax, -24(%rbp)   # store F
    movq 32(%rbp), %rax    # C
    movq %rax, -32(%rbp)   # store C
    movq 40(%rbp), %rax    # D
    movq %rax, -40(%rbp)   # store D
    movq 48(%rbp), %rax    # G
    movq %rax, -48(%rbp)   # store G

    # Now compute E = A*B (ni x nj)
    # We'll use r9 as loop counter i, but we need G pointer later. We'll store G on stack.
    # Use r9 = i, r10 = j, r11 = k? But we need r10 for F later, r11 for B.
    # We'll use local variables: r15 is nl, we'll keep it.
    # Use rcx = i, rdx = j, rsi = k? But rcx, rdx, rsi are scratch, we can use.

    # To keep it clean, we'll use:
    # r9 = i, r10 = j, r11 = k? But r11 is B, we'll load B each time? We'll use -16(%rbp) for B.

    # Let's use:
    # r9 = i (0..ni-1)
    # r10 = j (0..nj-1)
    # r11 = k (0..nk-1)
    # But we need r11 for B pointer, we'll load from stack each time.

    # Actually, we can dedicate:
    # rsi = i, rdi = j, rdx = k, but we need rdi for arguments? No, we have saved all.

    # Simpler: Use r9 for i, r10 for j, r11 for k. We'll load A, B from stack each time.

    # We also need E pointer, we have in r8. We'll keep r8 as E.

    # Compute E:
    movq $0, %r9          # i = 0
.L_E_i:
    cmpq %r12, %r9       # i < ni?
    jge .L_E_i_end

    movq $0, %r10         # j = 0
.L_E_j:
    cmpq %r13, %r10       # j < nj?
    jge .L_E_j_end

    # vector or scalar? We'll do scalar for simplicity now (but we can vectorize later).
    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0

    movq $0, %r11         # k = 0
.L_E_k:
    cmpq %r14, %r11       # k < nk?
    jge .L_E_k_end

    # A[i*nk + k]
    movq %r12, %rax
    imulq %r14, %rax      # i*nk
    addq %r11, %rax       # + k
    shlq $3, %rax
    movq -8(%rbp), %rcx   # A
    addq %rax, %rcx
    movsd (%rcx), %xmm1   # A[i][k]

    # B[k*nj + j]
    movq %r14, %rax
    imulq %r13, %rax      # k*nj
    addq %r10, %rax       # + j
    shlq $3, %rax
    movq -16(%rbp), %rcx  # B
    addq %rax, %rcx
    movsd (%rcx), %xmm2   # B[k][j]

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    jmp .L_E_k
.L_E_k_end:

    # Store E[i][j] = xmm0
    movq %r12, %rax
    imulq %r13, %rax      # i*nj
    addq %r10, %rax       # + j
    shlq $3, %rax
    movq %r8, %rcx        # E
    addq %rax, %rcx
    movsd %xmm0, (%rcx)

    incq %r10
    jmp .L_E_j
.L_E_j_end:

    incq %r9
    jmp .L_E_i
.L_E_i_end:

    # Now compute F = C*D (nj x nl) into F (-24(%rbp))
    # Use r9 = i (0..nj-1), r10 = j (0..nl-1), r11 = k (0..nm-1)
    # nm in rbx.
    # We'll load C, D from stack.

    movq -24(%rbp), %rdi  # F pointer
    movq -32(%rbp), %rsi  # C pointer
    movq -40(%rbp), %rdx  # D pointer

    # We'll use r9, r10, r11 as loops.
    movq $0, %r9          # i = 0
.L_F_i:
    cmpq %r13, %r9        # i < nj?
    jge .L_F_i_end

    movq $0, %r10         # j = 0
.L_F_j:
    cmpq %r15, %r10       # j < nl?
    jge .L_F_j_end

    vxorpd %xmm0, %xmm0, %xmm0  # sum=0
    movq $0, %r11         # k = 0
.L_F_k:
    cmpq %rbx, %r11       # k < nm?
    jge .L_F_k_end

    # C[i*nm + k]
    movq %r13, %rax
    imulq %rbx, %rax      # i*nm
    addq %r11, %rax       # + k
    shlq $3, %rax
    movq %rsi, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm1   # C[i][k]

    # D[k*nl + j]
    movq %rbx, %rax
    imulq %r15, %rax      # k*nl
    addq %r10, %rax       # + j
    shlq $3, %rax
    movq %rdx, %rcx
    addq %rax, %rcx
    movsd (%rcx), %xmm2   # D[k][j]

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    jmp .L_F_k
.L_F_k_end:

    # Store F[i][j] = xmm0
    movq %r13, %rax
    imulq %r15, %rax      # i*nl
    addq %r10, %rax       # + j
    shlq $3, %rax
    movq %rdi, %rcx
    addq %rax, %rcx
    movsd %xmm0, (%rcx)

    incq %r10
    jmp .L_F_j
.L_F_j_end:

    incq %r9
    jmp .L_F_i
.L_F_i_end:

    # Now compute G = E * F (ni x nl)
    # E is in r8 (ni x nj), F is in -24(%rbp) (nj x nl), G in -48(%rbp)

    movq -48(%rbp), %rcx  # G pointer
    movq -24(%rbp), %rdx  # F pointer

    # Loops: i (0..ni-1), j (0..nl-1), k (0..nj-1)
    movq $0, %r9          # i = 0
.L_G_i:
    cmpq %r12, %r9        # i < ni?
    jge .L_G_i_end

    movq $0, %r10         # j = 0
.L_G_j:
    cmpq %r15, %r10       # j < nl?
    jge .L_G_j_end

    vxorpd %xmm0, %xmm0, %xmm0
    movq $0, %r11         # k = 0
.L_G_k:
    cmpq %r13, %r11       # k < nj?
    jge .L_G_k_end

    # E[i*nj + k]
    movq %r12, %rax
    imulq %r13, %rax      # i*nj
    addq %r11, %rax       # + k
    shlq $3, %rax
    movq %r8, %rsi
    addq %rax, %rsi
    movsd (%rsi), %xmm1

    # F[k*nl + j]
    movq %r13, %rax
    imulq %r15, %rax      # k*nl
    addq %r10, %rax       # + j
    shlq $3, %rax
    movq %rdx, %rsi
    addq %rax, %rsi
    movsd (%rsi), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r11
    jmp .L_G_k
.L_G_k_end:

    # Store G[i][j] = xmm0
    movq %r12, %rax
    imulq %r15, %rax      # i*nl
    addq %r10, %rax       # + j
    shlq $3, %rax
    movq %rcx, %rsi
    addq %rax, %rsi
    movsd %xmm0, (%rsi)

    incq %r10
    jmp .L_G_j
.L_G_j_end:

    incq %r9
    jmp .L_G_i
.L_G_i_end:

    # restore callee-saved and return
    movq -8(%rbp), %rax   # dummy
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
