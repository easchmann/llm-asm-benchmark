    .text
    .globl mm2
    .type mm2, @function
    .align 16
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rax
    subq    $16, %rsp          # align and save some space

    # Arguments (System V AMD64):
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = alpha
    # %r9  = beta
    # Stack: [rbp+16+16] = tmp
    #         [rbp+16+24] = A
    #         [rbp+16+32] = B
    #         [rbp+16+40] = C
    #         [rbp+16+48] = D

    # Reload stack arguments
    movq    16(%rbp), %r11        # tmp
    movq    24(%rbp), %r10        # A
    movq    32(%rbp), %r12        # B
    movq    40(%rbp), %r13        # C
    movq    48(%rbp), %r14        # D

    movq    %rdi, %rax            # ni
    movq    %rsi, %rbx            # nj
    movq    %rdx, %rcx            # nk (reusing, but we need nl too)
    # Wait, let me be more careful.
    # Let me use different registers:
    # ni = %r15
    # nj = %r14 (but I already used %r14 for D)
    
    # Let me redo register assignments:
    # %r15 = ni
    # %rbx = nj
    # %r11 = nk
    # %r10 = nl
    # %r12 = tmp ptr
    # %r13 = A ptr
    # %r14 = B ptr
    # %r15 = C ptr  -- wait, conflict with ni
    
    # Let me restart register plan:
    # I'll reload everything cleanly.
    
    # Actually let me just use stack locals or carefully track.
    
    # Let me pop and restart cleanly.
    addq    $16, %rsp
    popq    %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    
    # Restart:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rax
    subq    $16, %rsp

    movq    %rdi, %r15            # r15 = ni
    movq    %rsi, %rbx            # rbx = nj
    movq    %rdx, %r12            # r12 = nk
    movq    %rcx, %r13            # r13 = nl
    
    # Get stack args (after push rbp, the base pointer points to saved rbp)
    # Original stack frame:
    # rbp+0  = saved rbp
    # rbp+8  = return addr
    # rbp+16 = tmp
    # rbp+24 = A
    # rbp+32 = B
    # rbp+40 = C
    # rbp+48 = D
    movq    16(%rbp), %r14        # r14 = tmp
    movq    24(%rbp), %rax        # rax = A
    movq    32(%rbp), %r11        # r11 = B
    movq    40(%rbp), %rcx        # rcx = C
    movq    48(%rbp), %rdx        # rdx = D
    
    # Keep alpha and beta in xmm registers or stack?
    # alpha = %r8 (in 80-bit? No, it's a double, passed in xmm1 for r8? No.)
    # Wait, in System V AMD64, integer args go in rdi,rsi,rdx,rcx,r8,r9,r10,r11
    # and floating point args go in xmm0, xmm1, xmm2, ...
    # The function signature is:
    # void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
    # So: ni=rdi, nj=rsi, nk=rdx, nl=rcx, alpha=xmm0, beta=xmm1, tmp=r8, A=r9, B=stack[0], C=stack[1], D=stack[2]
    
    # Oops! I was wrong about the calling convention. Let me fix.
    
    # Let me restart once more.
    
    addq    $16, %rsp
    popq    %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    
    # Now re-setup properly:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rax
    subq    $16, %rsp

    # System V AMD64 calling convention:
    # Integer args: rdi, rsi, rdx, rcx, r8, r9, r10, r11
    # Float args: xmm0, xmm1, xmm2, xmm3, ...
    # 
    # mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
    #
    # ni  = rdi
    # nj  = rsi
    # nk  = rdx
    # nl  = rcx
    # alpha = xmm0
    # beta  = xmm1
    # tmp = r8
    # A   = r9
    # B   = stack[rbp+16]
    # C   = stack[rbp+24]
    # D   = stack[rbp+32]
    
    movq    %rdi, %r15            # r15 = ni
    movq    %rsi, %rbx            # rbx = nj
    movq    %rdx, %r12            # r12 = nk
    movq    %rcx, %r13            # r13 = nl
    movq    %r8,  %r14            # r14 = tmp
    movq    %r9,  %rax            # rax = A
    
    # Load B, C, D from stack
    movq    16(%rbp), %r11        # r11 = B
    movq    24(%rbp), %rcx        # rcx = C
    movq    32(%rbp), %rdx        # rdx = D
    
    # alpha in xmm0, beta in xmm1 (preserve them)
    # Copy alpha and beta to save for later
    movsd   %xmm0, -8(%rsp)      # save alpha
    movsd   %xmm1, -16(%rsp)     # save beta
    
    # ============================================================
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # A is ni x nk, B is nk x nj, tmp is ni x nj
    # ============================================================
    
    # For each i in [0, ni):
    #   For each j in [0, nj):
    #     sum = 0
    #     For each k in [0, nk):
    #       sum += A[i*nk + k] * B[k*nj + j]
    #     tmp[i*nj + j] = alpha * sum
    
    movq    $0, %r10              # i = 0
    jmp     .L_i_check
.L_i_loop:
    movq    $0, %r8               # j = 0 (reuse r8? No, r8 was tmp. Use different)
    # Let me use %r10 for i, %r9 for j... but r9 was A. 
    # I'll use: i=%r10, j=%r9, k=%r8
    # But I need to save/restore or just be careful.
    
    # Let me use these loop counters:
    # i = %r10
    # j = %r9  (will clobber original A pointer, but we saved A in %rax)
    # k = %r8  (will clobber tmp ptr, but we saved tmp in %r14)
    
    # Actually, let me use:
    # i = %r10
    # j = %r11 -- no, r11 = B. 
    # Let me just use:
    # i = %r10
    # j = %r11 -- conflict with B pointer
    # 
    # OK let me be very explicit and use stack for some values, or save/restore.
    # 
    # Let me save B and C and D pointers in stack local variables.
    
    # Actually, I already have:
    # r15 = ni
    # rbx = nj
    # r12 = nk
    # r13 = nl
    # r14 = tmp
    # rax = A
    # r11 = B
    # rcx = C
    # rdx = D
    # 
    # For loops I need i, j, k. Let me use:
    # i = %r10
    # j = %r9
    # k = %r8
    # These will clobber r9 (A), r8 (tmp), but I have copies in rax and r14.
    # r11 (B) is safe.
    # rcx (C) is safe.
    # rdx (D) is safe.
    
    .L_i_check:
    cmpq    %r15, %r10
    jge     .L_phase1_done
    
    movq    $0, %r9               # j = 0
.L_j_loop:
    cmpq    %rbx, %r9
    jge     .L_i_incr
    
    # Compute sum_k A[i*nk+k] * B[k*nj+j]
    # i = %r10, j = %r9
    # A_ptr = rax + i*nk
    # B_ptr = r11 + j (then each k step: B += nj)
    
    # Set up pointers
    movq    %r10, %r8             # r8 = i (for computing A row start)
    mulq    %r12, %r8             # r8 = i * nk
    leaq    (%rax,%r8), %rsi      # rsi = &A[i*nk]
    
    movq    %r9, %r8              # r8 = j
    mulq    %rbx, %r8             # r8 = j * nj... wait, B is nk x nj, so element (k,j) is at k*nj + j
    # Actually B[k][j] = B[k*nj + j]
    leaq    (%r11,%r9), %rdi      # rdi = &B[0*nj + j] = &B[j]
    
    # Now loop over k
    movsd   $0.0, %xmm2           # sum = 0.0
    movq    $0, %r8               # k = 0
.L_k_loop:
    cmpq    %r12, %r8
    jge     .L_k_done
    
    # Load A[i*nk + k] and B[k*nj + j]
    movsd   (%rsi,%r8,8), %xmm3   # A[i*nk+k]
    movsd   (%rdi,%r8,8), %xmm4   # B[k*nj+j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2          # sum += A*B
    
    incq    %r8
    jmp     .L_k_loop
.L_k_done:
    # tmp[i*nj + j] = alpha * sum
    # alpha is at -8(%rsp)
    movsd   -8(%rsp), %xmm3
    mulsd   %xmm2, %xmm3          # alpha * sum
    movsd   %xmm3, (%r14,%r10,8)  # tmp[i*nj + j], but wait: tmp[i][j] = tmp[i*nj + j]
    # Hmm, I need to compute i*nj + j properly.
    # r14 = tmp base, index = i*nj + j
    # i = %r10, nj = %rbx, j = %r9
    # index = i*rbx + r9
    # Let me compute this:
    movq    %r10, %r8
    mulq    %rbx, %r8             # r8 = i * nj
    leaq    (%r14,%r8,%r9,1), %r10_ # Hmm, can't do two index regs with different scales easily
    # Actually: tmp[i*nj + j] = tmp + i*nj*8 + j*8 = tmp + (i*nj + j)*8
    # r14 is base of tmp (as pointer to doubles)
    # offset in bytes = (i*nj + j) * 8
    # I can do: lea with scaling: (r14, r10, 8) + r9*8 ... no, AT&T: (base, index, scale)
    # I want: tmp_base + i*nj*8 + j*8
    # That's: tmp_base + (i*nj + j) * 8
    # I can compute index = i*nj + j in a register, then:
    # movsd %xmm3, (%r14, %r10, 8) where r10 = index... but I clobbered r10
    
    # Let me just compute the offset:
    movq    %r10, %r8
    mulq    %rbx, %r8             # r8 = i * nj
    addq    %r9, %r8              # r8 = i * nj + j
    movsd   %xmm3, (%r14,%r8,8)  # tmp[r8] = alpha * sum
    
    incq    %r9
    jmp     .L_j_loop
    
.L_i_incr:
    incq    %r10
    jmp     .L_i_check
.L_phase1_done:
    
    # ============================================================
    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # tmp is ni x nj, C is nj x nl, D is ni x nl
    # ============================================================
    
    movq    $0, %r10              # i = 0
    jmp     .L_i2_check
.L_i2_loop:
    movq    $0, %r9               # j = 0
.L_j2_loop:
    cmpq    %r13, %r9             # nl, not nj!
    jge     .L_i2_incr
    
    # D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # i = %r10, j = %r9
    # tmp[i][k] = tmp[i*nj + k] for k in [0, nj)
    # C[k][j] = C[k*nl + j]
    
    # tmp row i: &tmp[i*nj]
    movq    %r10, %r8
    mulq    %rbx, %r8             # i * nj (nj = rbx)
    leaq    (%r14,%r8), %rsi      # rsi = &tmp[i*nj]
    
    # C col j: &C[j] (since C[k][j] = C[k*nl + j], step by nl)
    leaq    (%rcx,%r9), %rdi      # rdi = &C[0*nl + j] = &C[j]
    
    # D[i][j] offset
    movq    %r10, %r8
    mulq    %r13, %r8             # i * nl
    addq    %r9, %r8              # i * nl + j
    leaq    (%rdx,%r8,8), %r10_   # Hmm, let me just compute address
    
    # Sum over k in [0, nj)
    movsd   $0.0, %xmm2           # sum = 0
    movq    $0, %r8               # k = 0
.L_k2_loop:
    cmpq    %rbx, %r8             # nj
    jge     .L_k2_done
    
    movsd   (%rsi,%r8,8), %xmm3   # tmp[i*nj + k]
    movsd   (%rdi,%r8,8), %xmm4   # C[k*nl + j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    
    incq    %r8
    jmp     .L_k2_loop
.L_k2_done:
    
    # D[i][j] = beta * D[i][j] + sum
    # Load D[i][j]
    movq    %r10, %r8
    mulq    %r13, %r8             # i * nl
    addq    %r9, %r8              # i * nl + j
    movsd   (%rdx,%r8,8), %xmm3   # D[i][j]
    
    # Multiply by beta
    movsd   -16(%rsp), %xmm4      # beta
    mulsd   %xmm4, %xmm3          # beta * D[i][j]
    addsd   %xmm2, %xmm3          # + sum
    
    # Store back to D[i][j]
    movq    %r10, %r8
    mulq    %r13, %r8
    addq    %r9, %r8
    movsd   %xmm3, (%rdx,%r8,8)
    
    incq    %r9
    jmp     .L_j2_loop
    
.L_i2_incr:
    incq    %r10
    cmpq    %r15, %r10
    jl      .L_i2_loop
    jmp     .L_phase2_done
.L_i2_check:
    cmpq    %r15, %r10
    jge     .L_phase2_done
    jmp     .L_i2_loop
.L_phase2_done:
    
    addq    $16, %rsp
    popq    %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
