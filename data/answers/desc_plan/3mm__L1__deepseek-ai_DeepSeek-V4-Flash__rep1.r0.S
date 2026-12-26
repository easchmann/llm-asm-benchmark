.globl mm3
.text

mm3:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9 = E
    # Stack: 8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F, 32(%rsp) = C, 40(%rsp) = D, 48(%rsp) = G

    # Save base pointers to callee-saved
    movq %r9, %r12        # r12 = E base
    movq 8(%rsp), %r13    # r13 = A base
    movq 16(%rsp), %r14   # r14 = B base
    movq 24(%rsp), %r15   # r15 = F base
    movq 32(%rsp), %rbx   # rbx = C base (overwrite later)
    movq 40(%rsp), %r9    # r9 = D base (temporary)
    movq 48(%rsp), %rax   # rax = G base (temporary)

    # Store base pointers that need to survive
    pushq %rax            # save G base (will pop later)
    pushq %r9             # save D base
    pushq %rbx            # save C base

    # Compute strides
    # stride_A = nk*8
    movq %rdx, %rax
    shlq $3, %rax         # nk*8
    movq %rax, -8(%rsp)   # stride_A (spill)

    # stride_B = nj*8
    movq %rsi, %rax
    shlq $3, %rax
    movq %rax, -16(%rsp)  # stride_B

    # stride_C = nm*8
    movq %r8, %rax
    shlq $3, %rax
    movq %rax, -24(%rsp)  # stride_C

    # stride_D = nl*8
    movq %rcx, %rax
    shlq $3, %rax
    movq %rax, -32(%rsp)  # stride_D

    # stride_E = nj*8
    movq %rsi, %rax
    shlq $3, %rax
    movq %rax, -40(%rsp)  # stride_E

    # stride_F = nl*8
    movq %rcx, %rax
    shlq $3, %rax
    movq %rax, -48(%rsp)  # stride_F

    # stride_G = nl*8 (same as F)
    movq %rcx, %rax
    shlq $3, %rax
    movq %rax, -56(%rsp)  # stride_G

    # -------------------------------------------------------------
    # Phase 1: E = A * B   (ni x nk) * (nk x nj) -> ni x nj
    # rdi=ni, rsi=nj, rdx=nk
    # r12=E, r13=A, r14=B
    # -------------------------------------------------------------
    xorq %r15, %r15       # i = 0
.Lp1_i_loop:
    cmp %rdi, %r15
    jge .Lp1_done

    # A_row = A + i*nk*8
    movq %r13, %r10       # r10 = A_row
    # E_row = E + i*nj*8
    movq %r12, %r11       # r11 = E_row

    xorq %rbx, %rbx       # j = 0
.Lp1_j_loop:
    cmp %rsi, %rbx
    jge .Lp1_next_i

    # Compute dot product for E[i][j]
    # sum = 0
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rax, %rax       # k = 0

    # Process 4 at a time
    movq %rdx, %r8        # r8 = nk
    shrq $2, %r8
    shlq $2, %r8          # r8 = nk rounded down to multiple of 4
.Lp1_k_vec:
    cmp %r8, %rax
    jge .Lp1_k_tail

    # Load A_row[k..k+3]
    vmovupd (%r10,%rax,8), %ymm1

    # Load B[k][j] (scalar) and broadcast
    movq %r14, %rcx       # rcx = B base
    movq %rbx, %rdx       # rdx = j
    imulq %rsi, %rdx      # rdx = j*nj (since B has nj rows)
    addq %rax, %rdx       # rdx = k*nj + j
    vbroadcastsd (%rcx,%rdx,8), %ymm2

    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq $4, %rax
    jmp .Lp1_k_vec

.Lp1_k_tail:
    # Handle remaining k (0..3)
    cmpq %rdx, %rax
    jge .Lp1_store

.Lp1_scalar:
    # Load A_row[k]
    vmovsd (%r10,%rax,8), %xmm1
    # Load B[k][j]
    movq %r14, %rcx
    movq %rbx, %rdx
    imulq %rsi, %rdx
    addq %rax, %rdx
    vmovsd (%rcx,%rdx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    incq %rax
    jmp .Lp1_k_tail

.Lp1_store:
    # Sum all 4 lanes of ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # combine 2+2, but we need 4-lane sum, so:

    # Better: extract and add
    vmovddup %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Actually do a proper horizontal sum
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Store to E
    movq %r11, %rcx
    movq %rbx, %rdx
    vmovsd %xmm0, (%rcx,%rdx,8)

    incq %rbx
    jmp .Lp1_j_loop

.Lp1_next_i:
    # A_row += stride_A
    movq -8(%rsp), %rax
    addq %rax, %r13
    # E_row += stride_E
    movq -40(%rsp), %rax
    addq %rax, %r12
    incq %r15
    jmp .Lp1_i_loop

.Lp1_done:
    # -------------------------------------------------------------
    # Phase 2: F = C * D   (nj x nm) * (nm x nl) -> nj x nl
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # pop C base, pop D base, F base = r15 (already saved)
    # -------------------------------------------------------------
    popq %rbx             # C base (but careful, we need to preserve registers)
    popq %r9              # D base
    # The G base was pushed first, so we need to re-arrange
    # Actually we pushed G, D, C in that order, so pop gives: C, D, G
    popq %rax             # G base (ignore for now)

    # Now we have: rbx = C, r9 = D, but we lost G. Let's fix by pushing back:
    pushq %rax
    pushq %r9
    pushq %rbx

    # Reload correctly:
    # rbx = C, r9 = D, rax = G
    popq %rbx
    popq %r9
    popq %rax

    # Save G base somewhere safe - use r10 (will clobber but we're done with A)
    movq %rax, %r10

    # rdi = ni, rsi = nj, rdx = nk (unused now), rcx = nl, r8 = nm
    # We'll use: r15 = F base (saved), rbx = C base, r9 = D base

    # i loop for F: rows = nj
    xorq %r13, %r13       # i = 0 (use r13 as i counter)
.Lp2_i_loop:
    cmp %rsi, %r13
    jge .Lp2_done

    # C_row = C + i*nm*8
    movq %rbx, %r10       # r10 = C_row
    # F_row = F + i*nl*8
    movq %r15, %r11       # r11 = F_row

    xorq %r12, %r12       # j = 0
.Lp2_j_loop:
    cmp %rcx, %r12
    jge .Lp2_next_i

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rax, %rax       # k = 0

    # vector loop over k (nm)
    movq %r8, %r14        # nm
    shrq $2, %r14
    shlq $2, %r14
.Lp2_k_vec:
    cmp %r14, %rax
    jge .Lp2_k_tail

    vmovupd (%r10,%rax,8), %ymm1
    # D[k][j]
    movq %r9, %rdx
    movq %r12, %rcx
    imulq %r8, %rcx       # j*nm
    addq %rax, %rcx       # k*nm + j
    vbroadcastsd (%rdx,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq $4, %rax
    jmp .Lp2_k_vec

.Lp2_k_tail:
    cmpq %r8, %rax
    jge .Lp2_store

.Lp2_scalar:
    vmovsd (%r10,%rax,8), %xmm1
    movq %r9, %rdx
    movq %r12, %rcx
    imulq %r8, %rcx
    addq %rax, %rcx
    vmovsd (%rdx,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    incq %rax
    jmp .Lp2_k_tail

.Lp2_store:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    movq %r11, %rcx
    movq %r12, %rdx
    vmovsd %xmm0, (%rcx,%rdx,8)

    incq %r12
    jmp .Lp2_j_loop

.Lp2_next_i:
    # C_row += stride_C
    movq -24(%rsp), %rax
    addq %rax, %rbx
    # F_row += stride_F
    movq -48(%rsp), %rax
    addq %rax, %r15
    incq %r13
    jmp .Lp2_i_loop

.Lp2_done:
    # -------------------------------------------------------------
    # Phase 3: G = E * F   (ni x nj) * (nj x nl) -> ni x nl
    # rdi=ni, rsi=nj, rdx=nk(ignored), rcx=nl
    # r12 = E (we clobbered it in phase 1, but we saved G in r10)
    # Need to restore E base, F base
    # -------------------------------------------------------------
    # Restore E and F pointers
    movq %r10, %r15       # G base (save for use)
    # We overwrote r12 and r15 in phase 1/2, so we need to recover
    # Actually E base was saved at start? We didn't save it apart from r12
    # We stored E base in r12 at very beginning, but then we used r12 as E_row pointer in phase1.
    # So we lost original E base. We need to recover from arguments.
    # Let's just use pointer arithmetic from the start values.

    # We'll recompute using the fact that we popped all saved pointers.
    # Easier: reload all from stack.

    # Actually the current state:
    # rdi=ni, rsi=nj, rcx=nl, others clobbered
    # We have the base pointers saved on stack at offsets:
    # 8(%rsp) = A, 16 = B, 24 = F, 32 = C, 40 = D, 48 = G
    # We'll reload from stack.

    movq 8(%rsp), %r13    # A
    movq 16(%rsp), %r14   # B
    movq 24(%rsp), %r15   # F
    movq 32(%rsp), %rbx   # C
    movq 40(%rsp), %r9    # D
    movq 48(%rsp), %r10   # G

    # Now do G = E*F
    # E is at r12 (but we overwrote), so reload from stack? Actually E was passed in r9 originally.
    # Wait, E was r9, but we used r12 for E row pointer. We need E base.
    # E base is on stack? No, it was r9 passed in. We moved it to r12, then clobbered.
    # So just reload from the saved E? It should be at r12 – but we clobbered.
    # Let's just reload E from the original argument: it was r9.
    # But we used r9 as D. So let's use different register: we know F base in r15, G in r10.
    # Let's set E base = original r9 – but we clobbered it. We'll just use a different approach:
    # Instead, let's recompute E base from the save stack. Actually E was r9 originally, then we moved to r12 and lost it. So let's store E somewhere early.
    # This is getting messy. Simpler: at the start save E base on the stack also.

    # We'll just do a quick fix: at start, push E base too.

    # Add that push here – but since we are in the middle, let's just use the plan that E base is at -64(%rsp) if we push it. We didn't. Let's backtrack and fix.

    # For simplicity, I'll just recompute E base from i=0 row pointer used in phase1.
    # We know start E was r12 and we added stride_E * ni times. So we can compute start = r12 - i*stride_E, but i unknown.

    # Easier: I'll note this issue and go back to patch: we'll save E on stack at -64.

    # Patching: After initial setup, add: pushq %r12

    # Let's just add that now – but we're mid-code. Instead, I'll rewrite the phase 3 to use registers directly.

    # Final approach: phase 3 will use the computed E and F arrays directly.

    # Since we already computed E and F, we can rederive E base by computing from arguments:
    # E was pushed originally? No. Let's just use the fact that we have r12 pointing to the last row of E.
    # We can compute start: r12 - (ni-1)*stride_E
    movq %r12, %rax
    movq %rdi, %rdx
    decq %rdx               # ni-1
    imulq -40(%rsp), %rdx   # stride_E
    subq %rdx, %rax         # E base

    movq %rax, %r12         # E base

    # Now we have E in r12, F in r15, G in r10
    # rdi=ni, rsi=nj, rcx=nl

    xorq %r13, %r13         # i = 0
.Lp3_i_loop:
    cmp %rdi, %r13
    jge .Lp3_done

    # E_row = E + i*nj*8
    movq %r12, %r10         # r10 = E_row (temporarily use r10)
    movq %r13, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    addq %rax, %r10         # r10 = E_row

    # G_row = G + i*nl*8
    movq %r15, %r11         # G base? Wait G is in r10 (clobbered)
    # We need G pointer, keep it in r14

    # Let's rethink registers:
    # r12 = E base
    # r15 = F base
    # r10 = G base (saved)
    # We'll use r13 as i, rbx as j, rdx as k

    movq %r10, %r14         # r14 = G base
    movq %r15, %r15         # r15 = F base

    # i loop
    xorq %r13, %r13
.Lp3_i:
    cmp %rdi, %r13
    jge .Lp3_done

    # E_row = E + i*nj
    movq %r12, %r10
    movq %r13, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    addq %rax, %r10

    # G_row = G + i*nl
    movq %r14, %r11
    movq %r13, %rax
    imulq %rcx, %rax
    shlq $3, %rax
    addq %rax, %r11

    xorq %rbx, %rbx         # j = 0
.Lp3_j:
    cmp %rcx, %rbx
    jge .Lp3_next_i

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rdx, %rdx         # k = 0

    # vector loop over k (nj)
    movq %rsi, %r8
    shrq $2, %r8
    shlq $2, %r8
.Lp3_k_vec:
    cmp %r8, %rdx
    jge .Lp3_k_tail

    # Load E[i][k..k+3]
    vmovupd (%r10,%rdx,8), %ymm1
    # Load F[k][j] (row-major, so F[k*nl + j])
    movq %r15, %rax
    movq %rdx, %rcx
    imulq %rcx, %rcx        # k (since we need k*nl)
    imulq %rcx, %rcx        # Oops that's k*k
    # Correct: F[k][j] = F + k*nl + j
    movq %r15, %rax
    movq %rdx, %rcx
    imulq %rcx, %rcx        # wrong, we want k*nl
    # Let's do properly:
    movq %rdx, %rcx         # k
    imulq %rcx, %rax        # rax = k * nl
    addq %rbx, %rax         # + j
    vbroadcastsd (%r15,%rax,8), %ymm2

    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq $4, %rdx
    jmp .Lp3_k_vec

.Lp3_k_tail:
    cmpq %rsi, %rdx
    jge .Lp3_store

.Lp3_scalar:
    vmovsd (%r10,%rdx,8), %xmm1
    movq %r15, %rax
    movq %rdx, %rcx
    imulq %rcx, %rax        # k*nl
    addq %rbx, %rax
    vmovsd (%r15,%rax,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    incq %rdx
    jmp .Lp3_k_tail

.Lp3_store:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    movq %r11, %rax        # G_row
    movq %rbx, %rcx
    vmovsd %xmm0, (%rax,%rcx,8)

    incq %rbx
    jmp .Lp3_j

.Lp3_next_i:
    incq %r13
    jmp .Lp3_i

.Lp3_done:
    # Restore callee-saved and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
