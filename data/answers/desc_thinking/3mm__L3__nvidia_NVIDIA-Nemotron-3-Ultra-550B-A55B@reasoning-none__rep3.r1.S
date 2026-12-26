.text
.globl mm3
.type mm3,@function
mm3:
    # System V AMD64 calling convention:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # stack (relative to RSP on entry): [rsp+0]=ret, [rsp+8]=E, [rsp+16]=A, [rsp+24]=B, [rsp+32]=F, [rsp+40]=C, [rsp+48]=D, [rsp+56]=G

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save dimension arguments to callee-saved registers
    movq %rdi, %r15    # r15 = ni
    movq %rsi, %r14    # r14 = nj
    movq %rdx, %r13    # r13 = nk
    movq %rcx, %r12    # r12 = nl
    movq %r8,  %r11    # r11 = nm

    # Load pointer arguments from stack
    movq 16(%rbp), %r9   # r9  = E (ni*nj)
    movq 24(%rbp), %r8   # r8  = A (ni*nk)
    movq 32(%rbp), %rcx  # rcx = B (nk*nj)
    movq 40(%rbp), %rdx  # rdx = F (nj*nl)
    movq 48(%rbp), %rsi  # rsi = C (nj*nm)
    movq 56(%rbp), %rdi  # rdi = D (nm*nl)
    movq 64(%rbp), %rbx  # rbx = G (ni*nl)

    # ============================================================
    # Step 1: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # ============================================================
    testq %r15, %r15
    jz .L_step1_done
    movq %r15, %rbp              # %rbp = loop counter i (ni)
.L_i_loop_ab:
    testq %r14, %r14
    jz .L_i_loop_ab_next
    movq %r14, %r10              # %r10 = loop counter j (nj)
.L_j_loop_ab:
    vxorpd %xmm0, %xmm0, %xmm0   # accumulator = 0
    testq %r13, %r13
    jz .L_store_e
    movq %r13, %rax              # %rax = loop counter k (nk)
    # Address of A[i*nk + k] = A + (i*nk + k)*8
    movq %rbp, %rdi
    imulq %r13, %rdi             # %rdi = i * nk
    leaq (%r8,%rdi,8), %rsi      # %rsi = &A[i*nk]
    # Address of B[k*nj + j] = B + (k*nj + j)*8.
    # Base for k=0: B + j*8. Stride for k: nj*8.
    movq %r10, %rdi
    decq %rdi                    # j-1
    imulq %r14, %rdi             # (j-1)*nj
    leaq (%rcx,%rdi,8), %rdi     # %rdi = &B[(j-1)*nj] = B + j*8 - nj*8
    # We want to start at B + j*8, so add nj*8 to rdi before loop or adjust indexing.
    # Simpler: rdi = B + j*8
    movq %rcx, %rdi
    movq %r10, %rsi
    decq %rsi
    imulq %r14, %rsi
    addq %rsi, %rdi              # %rdi = B + (j-1)*nj*8? No.
    # Correct: index = k*nj + j. 0-based j is in r10-1.
    movq %rcx, %rdi
    movq %r10, %rsi
    decq %rsi                    # j (0-based)
    leaq (%rdi,%rsi,8), %rdi     # %rdi = B + j*8
.L_k_loop_ab:
    movsd (%rsi), %xmm1          # load A[i*nk + k]
    movsd (%rdi), %xmm2          # load B[k*nj + j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi                # next k in A (stride 1)
    leaq (%rdi,%r14,8), %rdi     # next k in B (stride nj)
    decq %rax
    jnz .L_k_loop_ab
.L_store_e:
    # Store to E[i*nj + j] (0-based indices i=rbp-1, j=r10-1)
    movq %rbp, %rax
    decq %rax                    # i (0-based)
    imulq %r14, %rax             # i * nj
    movq %r10, %rdi
    decq %rdi                    # j (0-based)
    addq %rdi, %rax              # i*nj + j
    movsd %xmm0, (%r9,%rax,8)    # E[i*nj + j]
    decq %r10
    jnz .L_j_loop_ab
.L_i_loop_ab_next:
    decq %rbp
    jnz .L_i_loop_ab
.L_step1_done:

    # ============================================================
    # Step 2: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # ============================================================
    testq %r14, %r14
    jz .L_step2_done
    movq %r14, %rbp              # %rbp = loop counter i (nj)
.L_i_loop_cd:
    testq %r12, %r12
    jz .L_i_loop_cd_next
    movq %r12, %r10              # %r10 = loop counter j (nl)
.L_j_loop_cd:
    vxorpd %xmm0, %xmm0, %xmm0
    testq %r11, %r11
    jz .L_store_f
    movq %r11, %rax              # %rax = loop counter k (nm)
    # C[i*nm + k] : base C + i*nm*8, stride 8
    movq %rbp, %rdi
    decq %rdi                    # i (0-based)
    imulq %r11, %rdi             # i * nm
    leaq (%rsi,%rdi,8), %rsi     # %rsi = &C[i*nm]
    # D[k*nl + j] : base D + j*8, stride nl*8
    movq %rdi, %rdi              # D is in %rdi (from prologue)
    movq %r10, %rcx
    decq %rcx                    # j (0-based)
    leaq (%rdi,%rcx,8), %rdi     # %rdi = &D[j]
.L_k_loop_cd:
    movsd (%rsi), %xmm1
    movsd (%rdi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    leaq (%rdi,%r12,8), %rdi     # stride nl
    decq %rax
    jnz .L_k_loop_cd
.L_store_f:
    # F[i*nl + j] (i=rbp-1, j=r10-1). F pointer is in %rdx.
    movq %rbp, %rax
    decq %rax
    imulq %r12, %rax
    movq %r10, %rdi
    decq %rdi
    addq %rdi, %rax
    movsd %xmm0, (%rdx,%rax,8)
    decq %r10
    jnz .L_j_loop_cd
.L_i_loop_cd_next:
    decq %rbp
    jnz .L_i_loop_cd
.L_step2_done:

    # ============================================================
    # Step 3: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # ============================================================
    testq %r15, %r15
    jz .L_done
    movq %r15, %rbp              # %rbp = loop counter i (ni)
.L_i_loop_ef:
    testq %r12, %r12
    jz .L_i_loop_ef_next
    movq %r12, %r10              # %r10 = loop counter j (nl)
.L_j_loop_ef:
    vxorpd %xmm0, %xmm0, %xmm0
    testq %r14, %r14
    jz .L_store_g
    movq %r14, %rax              # %rax = loop counter k (nj)
    # E[i*nj + k] : base E + i*nj*8, stride 8
    movq %rbp, %rdi
    decq %rdi
    imulq %r14, %rdi
    leaq (%r9,%rdi,8), %rsi      # %rsi = &E[i*nj] (E in r9)
    # F[k*nl + j] : base F + j*8, stride nl*8
    movq %r10, %rdi
    decq %rdi                    # j (0-based)
    leaq (%rdx,%rdi,8), %rdi     # %rdi = &F[j] (F in rdx)
.L_k_loop_ef:
    movsd (%rsi), %xmm1
    movsd (%rdi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    leaq (%rdi,%r12,8), %rdi     # stride nl
    decq %rax
    jnz .L_k_loop_ef
.L_store_g:
    # G[i*nl + j] (i=rbp-1, j=r10-1). G pointer is in %rbx.
    movq %rbp, %rax
    decq %rax
    imulq %r12, %rax
    movq %r10, %rdi
    decq %rdi
    addq %rdi, %rax
    movsd %xmm0, (%rbx,%rax,8)
    decq %r10
    jnz .L_j_loop_ef
.L_i_loop_ef_next:
    decq %rbp
    jnz .L_i_loop_ef

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
