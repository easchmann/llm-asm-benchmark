.text
.globl mm3
.type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load sizes
    movq    %rdi, %r14        # r14 = ni
    movq    %rsi, %rbx        # rbx = nj
    movq    %rdx, %r12        # r12 = nk
    movq    %rcx, %r13        # r13 = nl
    movq    %r8,  %r15        # r15 = nm

    # Load pointers from stack
    movq    16(%rbp), %r9     # A
    movq    24(%rbp), %r10    # B
    movq    32(%rbp), %rax    # F (pointer)
    movq    40(%rbp), %r11    # C
    movq    48(%rbp), %rcx    # D
    movq    56(%rbp), %rdx    # G

    # Save matrix pointers we'll need later (F, C, D, G)
    # Keep A in r9, B in r10, E is rdi originally (now free), F in rbp-8, etc.
    movq    %rax, -8(%rbp)    # save F
    movq    %r11, -16(%rbp)   # save C
    movq    %rcx, -24(%rbp)   # save D
    movq    %rdx, -32(%rbp)   # save G

    # -----------------------------------------------------------------
    # Phase 1: E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # E pointer is original rdi (now in r9? actually rdi was 1st arg)
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Let's restore E from initial r9? But we overwrote r9 with A. So save E earlier.
    # Actually we moved A into r9, but E was in r9 originally.
    # Let's fix: original:
    #   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    #   then stack: 16=A, 24=B, 32=F, 40=C, 48=D, 56=G
    # We already stored:
    #   r14=ni, rbx=nj, r12=nk, r13=nl, r15=nm
    # Now restore E from original r9 (saved before we clobbered r9)
    # But we already used r9 for A. We can get E from initial value? 
    # We haven't saved original r9 yet. We need to save it early.
    # Looking back: we didn't save original r9. Let's adjust: we still have r9? 
    # Actually we've overwritten r9 with A. We need E's value.
    # Original registers after SysV: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Then stack: 16=A, 24=B, 32=F, 40=C, 48=D, 56=G
    # We stored r14=ni, rbx=nj, r12=nk, r13=nl, r15=nm.
    # We need E. Let's go back and save r9 before overwriting.
    # But we've already done that. To fix, we'll fetch E from r9 before it's clobbered.
    # Since we haven't clobbered r9 yet (only after loading A), but we did `movq 16(%rbp), %r9` which already replaced r9.
    # We need to save it earlier. I'll rewrite from scratch.

    # Rewritten prolog:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        # ni
    movq    %rsi, %rbx        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8,  %r15        # nm

    # Save original pointer args that are in registers
    movq    %r9, -40(%rbp)    # save E
    # Now load other pointers from stack
    movq    16(%rbp), %r9     # A
    movq    24(%rbp), %r10    # B
    movq    32(%rbp), %rax    # F
    movq    40(%rbp), %r11    # C
    movq    48(%rbp), %rcx    # D
    movq    56(%rbp), %rdx    # G
    
    # Save these pointers
    movq    %rax, -8(%rbp)    # F
    movq    %r11, -16(%rbp)   # C
    movq    %rcx, -24(%rbp)   # D
    movq    %rdx, -32(%rbp)   # G
    
    # Get E back
    movq    -40(%rbp), %rdi   # rdi = E

    # -----------------------------------------------------------------
    # Phase 1: E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # rdi = E, r9 = A, r10 = B
    xorl    %eax, %eax        # i = 0
.L1_i_loop:
    cmpq    %r14, %rax        # i < ni?
    jge     .L1_i_done

    # Compute row pointers
    # A row = A + i*nk*8
    movq    %rax, %rcx
    imulq   %r12, %rcx        # i*nk
    leaq    (%r9,%rcx,8), %rsi # rsi = A_row

    # E row = E + i*nj*8
    movq    %rax, %rdx
    imulq   %rbx, %rdx        # i*nj
    leaq    (%rdi,%rdx,8), %r8 # r8 = E_row

    xorl    %ecx, %ecx        # j = 0
.L1_j_loop:
    cmpq    %rbx, %rcx        # j < nj?
    jge     .L1_j_done

    # dot product: sum over k
    xorl    %edx, %edx        # k = 0
    xorpd   %xmm0, %xmm0      # sum = 0.0
.L1_k_loop:
    cmpq    %r12, %rdx
    jge     .L1_k_done

    # load A[i][k]
    movsd   (%rsi,%rdx,8), %xmm1
    # load B[k][j] -> address = B + k*nj*8 + j*8
    movq    %rdx, %r11
    imulq   %rbx, %r11        # k*nj
    addq    %rcx, %r11        # k*nj + j
    movsd   (%r10,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L1_k_loop

.L1_k_done:
    # store sum to E[i][j]
    movsd   %xmm0, (%r8,%rcx,8)

    incq    %rcx
    jmp     .L1_j_loop

.L1_j_done:
    incq    %rax
    jmp     .L1_i_loop

.L1_i_done:

    # -----------------------------------------------------------------
    # Phase 2: F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # get C, D, F pointers
    movq    -16(%rbp), %r9   # C
    movq    -24(%rbp), %r10  # D
    movq    -8(%rbp), %rdi   # F

    xorl    %eax, %eax        # i = 0
.L2_i_loop:
    cmpq    %rbx, %rax        # i < nj?
    jge     .L2_i_done

    # C row = C + i*nm*8
    movq    %rax, %rcx
    imulq   %r15, %rcx        # i*nm
    leaq    (%r9,%rcx,8), %rsi

    # F row = F + i*nl*8
    movq    %rax, %rdx
    imulq   %r13, %rdx        # i*nl
    leaq    (%rdi,%rdx,8), %r8

    xorl    %ecx, %ecx        # j = 0
.L2_j_loop:
    cmpq    %r13, %rcx        # j < nl?
    jge     .L2_j_done

    xorl    %edx, %edx        # k = 0
    xorpd   %xmm0, %xmm0
.L2_k_loop:
    cmpq    %r15, %rdx
    jge     .L2_k_done

    movsd   (%rsi,%rdx,8), %xmm1
    # D[k][j] = D + k*nl*8 + j*8
    movq    %rdx, %r11
    imulq   %r13, %r11        # k*nl
    addq    %rcx, %r11        # k*nl + j
    movsd   (%r10,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L2_k_loop

.L2_k_done:
    movsd   %xmm0, (%r8,%rcx,8)

    incq    %rcx
    jmp     .L2_j_loop

.L2_j_done:
    incq    %rax
    jmp     .L2_i_loop

.L2_i_done:

    # -----------------------------------------------------------------
    # Phase 3: G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    # Get E (from -40), F (from -8), G (from -32)
    movq    -40(%rbp), %rdi   # E
    movq    -8(%rbp), %rsi    # F
    movq    -32(%rbp), %rdx   # G

    xorl    %eax, %eax        # i = 0
.L3_i_loop:
    cmpq    %r14, %rax        # i < ni?
    jge     .L3_i_done

    # E row = E + i*nj*8
    movq    %rax, %rcx
    imulq   %rbx, %rcx        # i*nj
    leaq    (%rdi,%rcx,8), %r8

    # G row = G + i*nl*8
    movq    %rax, %rcx
    imulq   %r13, %rcx        # i*nl
    leaq    (%rdx,%rcx,8), %r9

    xorl    %ecx, %ecx        # j = 0
.L3_j_loop:
    cmpq    %r13, %rcx        # j < nl?
    jge     .L3_j_done

    xorl    %r10d, %r10d      # k = 0
    xorpd   %xmm0, %xmm0
.L3_k_loop:
    cmpq    %rbx, %r10        # k < nj?
    jge     .L3_k_done

    # E[i][k] = E + i*nj*8 + k*8
    movq    %r10, %r11
    imulq   %rbx, %r11        # i*nj + k? no, use r8 + k*8
    movsd   (%r8,%r10,8), %xmm1

    # F[k][j] = F + k*nl*8 + j*8
    movq    %r10, %r11
    imulq   %r13, %r11        # k*nl
    addq    %rcx, %r11        # k*nl + j
    movsd   (%rsi,%r11,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .L3_k_loop

.L3_k_done:
    movsd   %xmm0, (%r9,%rcx,8)

    incq    %rcx
    jmp     .L3_j_loop

.L3_j_done:
    incq    %rax
    jmp     .L3_i_loop

.L3_i_done:

    # epilog
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
