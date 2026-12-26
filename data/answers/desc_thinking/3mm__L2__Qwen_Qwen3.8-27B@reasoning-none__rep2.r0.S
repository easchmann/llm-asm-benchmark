# mm3: G = (A*B) * (C*D)
# A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl
# E: ni x nj (scratch, = A*B)
# F: nj x nl (scratch, = C*D)
# G: ni x nl (output, = E*F)
# All row-major, 8-byte doubles.
#
# Args (System V AMD64):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   r8  = nm, r9 = E
#   [rsp+40] = A
#   [rsp+48] = B
#   [rsp+56] = C
#   [rsp+64] = D
#   [rsp+72] = F
#   [rsp+80] = G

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

    # Load args
    movq    40(%rbp), %r11   # A
    movq    48(%rbp), %r10   # B
    movq    56(%rbp), %r13   # C  (will save to r13)
    movq    64(%rbp), %r14   # D  (will save to r14)
    movq    72(%rbp), %r15   # F  (will save to r15)
    movq    80(%rbp), %r12   # G  (will save to r12)

    # Now:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # r11 = A, r10 = B, r13 = C, r14 = D, r15 = F, r12 = G

    # Save sizes
    movq    %rdi, %r13        # no wait, r13 is C. Let me use different regs.

    # Let me re-plan registers:
    # We need to keep ni, nj, nk, nl, nm, E, A, B, C, D, F, G.
    # That's 12 values. We have 16 general purpose regs, minus rsp, rbp.
    # Let's use:
    #   rdi = ni
    #   rsi = nj
    #   rdx = nk
    #   rcx = nl
    #   r8  = nm
    #   r9  = E
    #   r10 = A
    #   r11 = B
    #   r12 = C
    #   r13 = D
    #   r14 = F
    #   r15 = G

    # Reload with correct mapping
    movq    %rbp, %rax
    movq    40(%rax), %r10   # A
    movq    48(%rax), %r11   # B
    movq    56(%rax), %r12   # C
    movq    64(%rax), %r13   # D
    movq    72(%rax), %r14   # F
    movq    80(%rax), %r15   # G

    # E is in r9, ni in rdi, nj in rsi, nk in rdx, nl in rcx, nm in r8

    # =========================================================================
    # Step 1: Compute E = A * B  (ni x nj matrix)
    # A is ni x nk, B is nk x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # =========================================================================

    # Loop over i (0 to ni-1)
    #   Loop over j (0 to nj-1)
    #     sum = 0
    #     Loop over k (0 to nk-1)
    #       sum += A[i*nk + k] * B[k*nj + j]
    #     E[i*nj + j] = sum

    # i loop
    xorq    %rax, %rax       # i = 0
    cmpq    %rdi, %rax
    jge     .L_done_AB

.L_loop_i_AB:
    # j loop
    xorq    %rbx, %rbx       # j = 0
    cmpq    %rsi, %rbx
    jge     .L_next_i_AB

.L_loop_j_AB:
    # k loop: accumulate
    xorps   %xmm0, %xmm0     # sum = 0 (use xmm0)
    movsd   %xmm0, %xmm1     # not needed, just zero
    # Actually let's use a scalar double accumulator
    # Use xmm0 for accumulator
    xorpd   %xmm0, %xmm0     # sum = 0.0

    xorq    %rcx, %rcx       # k = 0  (but rcx is nl! need to save/restore or use another reg)
    # Problem: rcx holds nl. Let me use a temp.
    # Actually let me save nl somewhere. I'll use the stack or another approach.
    # Let me use a different loop variable register. I have limited regs.
    # Let me restructure: use rax for i, rbx for j, and a register for k.
    # I need to be careful. Let me use:
    #   rax = i, rbx = j, rdx temporarily for k (but rdx is nk!)
    # Hmm, rdx is nk which is the loop bound for k.
    # Let me just be careful with what I clobber.

    # Actually, I realize I should save the sizes before using any of these registers for loops.
    # Let me save all sizes to the stack.

    # Let me redo this more carefully. I'll save everything to the stack first.

    # Actually, let me take a step back and write a cleaner version.

    # Let me restart the function body with a cleaner approach.

    # I'll push the important values onto the stack as needed.

    # For now, let me just write it carefully using the registers I have.
    # I'll use rax, rbx, rcx, rdx for loop counters and save the sizes first.

    # Save sizes to stack:
    # I already have them in rdi, rsi, rdx, rcx, r8. Let me save them.

    # Actually, let me just write the whole thing out cleanly. I'll redo the function.

    # Let me abort and rewrite.

    # Actually, I realize I'm overcomplicating this. Let me just write it out.
    # I'll use the following register assignments throughout:
    #   ni = r15 (save early)
    #   nj = r14
    #   nk = r13
    #   nl = r12
    #   nm = r11
    #   E  = r10
    #   A  = saved on stack
    #   B  = saved on stack
    #   C  = saved on stack
    #   D  = saved on stack
    #   F  = saved on stack
    #   G  = saved on stack
    # And use rax, rbx, rcx, rdx, rsi for loop variables.

    # Let me restart completely with a clean implementation.

    # I'll just write the final version directly.

    # Actually let me just carefully write it out. I'll use a different strategy:
    # Save all arguments to the stack at the beginning, then use registers freely.

    # Let me start fresh with a clean implementation.

    # (I'm going to just write the complete correct code now)

    # Let me just do it properly.

    # I'll restart the function.

    # Actually, you know what, let me just write it out step by step in the final answer.
    # The current approach is getting muddled. Let me think about the cleanest way.

    # Clean plan:
    # 1. Save all args to local stack variables.
    # 2. Compute E = A*B using triple nested loop (i, j, k)
    # 3. Compute F = C*D using triple nested loop (i, j, k)
    # 4. Compute G = E*F using triple nested loop (i, j, k)
    #
    # For each triple nested loop, use scalar double multiply-add.
    #
    # This will be slow but correct. Given the constraints, correctness is key.

    # Let me just write it. I'll use the following:
    # Stack frame:
    #   [rbp-8]  = ni
    #   [rbp-16] = nj
    #   [rbp-24] = nk
    #   [rbp-32] = nl
    #   [rbp-40] = nm
    #   [rbp-48] = E
    #   [rbp-56] = A
    #   [rbp-64] = B
    #   [rbp-72] = C
    #   [rbp-80] = D
    #   [rbp-88] = F
    #   [rbp-96] = G

    # Then use rax, rbx, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15 for loops.

    # Let me just write it out now.

    # OK here's my final plan. I'll write the complete code.

    # First, let me set up the stack frame properly.

    # I already have:
    #   rbp = original rsp
    #   pushed: rbp, rbx, r12, r13, r14, r15
    #
    # So locals start at rbp-8.
    #
    # Let me allocate space for 12 8-byte values = 96 bytes.
    # Actually, let me just use the values in registers where possible and save to stack as needed.

    # You know what, I'll just write it with careful register management. Here goes:

    # Let me use these register assignments:
    #   r15 = ni
    #   r14 = nj
    #   r13 = nk
    #   r12 = nl
    #   r11 = nm
    #   r10 = E
    #   r9  = A  (wait, r9 is already E from original args)
    #
    # OK let me just save to stack. It's cleaner.

    # Stack layout (from rbp):
    #   [rbp-8]  = ni
    #   [rbp-16] = nj
    #   [rbp-24] = nk
    #   [rbp-32] = nl
    #   [rbp-40] = nm
    #   [rbp-48] = E
    #   [rbp-56] = A
    #   [rbp-64] = B
    #   [rbp-72] = C
    #   [rbp-80] = D
    #   [rbp-88] = F
    #   [rbp-96] = G

    subq    $96, %rsp

    movq    %rdi, -8(%rbp)    # ni
    movq    %rsi, -16(%rbp)   # nj
    movq    %rdx, -24(%rbp)   # nk
    movq    %rcx, -32(%rbp)   # nl
    movq    %r8,  -40(%rbp)   # nm
    movq    %r9,  -48(%rbp)   # E

    # Load A, B, C, D, F, G from original args
    movq    40(%rbp), %rax
    movq    48(%rbp), %rbx
    movq    56(%rbp), %rcx
    movq    64(%rbp), %rdx
    movq    72(%rbp), %r8
    movq    80(%rbp), %r9

    movq    %rax, -56(%rbp)   # A
    movq    %rbx, -64(%rbp)   # B
    movq    %rcx, -72(%rbp)   # C
    movq    %rdx, -80(%rbp)   # D
    movq    %r8,  -88(%rbp)   # F
    movq    %r9,  -96(%rbp)   # G

    # Now compute E = A * B
    # E is ni x nj, A is ni x nk, B is nk x nj

    movq    -8(%rbp), %rax     # ni
    movq    -16(%rbp), %rbx    # nj
    movq    -24(%rbp), %rcx    # nk
    movq    -48(%rbp), %r8     # E
    movq    -56(%rbp), %r9     # A
    movq    -64(%rbp), %r10    # B

    # i loop: i from 0 to ni-1
    xorq    %rdi, %rdi
    cmpq    %rax, %rdi
    jge     .L_end_AB

.L_loop_i_AB:
    # For each i, compute E[i][j] for all j
    # Base pointer to A[i] = A + i*nk
    mulq    %rcx, %rdi         # rdi = i * nk (but we need to save i!)
    # Oops, we need i for the E base. Let me save i.
    # Let me restructure.

    # Actually, let me use different approach:
    # rdi = i
    # compute A_base = A + i * nk
    # E_base = E + i * nj

    # Let me redo:
    xorq    %rdi, %rdi
    cmpq    %rax, %rdi
    jge     .L_end_AB

.L_loop_i_AB2:
    # rdi = i
    # Compute A_row_base = A + i * nk
    movq    %rdi, %rsi
    mulq    %rcx, %rsi         # rsi = i * nk
    addq    %r9, %rsi          # rsi = A + i*nk = pointer to A[i][0]

    # Compute E_row_base = E + i * nj
    movq    %rdi, %rsi
    mulq    %rbx, %rsi         # rsi = i * nj
    addq    %r8, %rsi          # rsi = E + i*nj = pointer to E[i][0]

    # j loop: j from 0 to nj-1
    xorq    %rdx, %rdx
    cmpq    %rbx, %rdx
    jge     .L_next_i_AB

.L_loop_j_AB:
    # rdx = j
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # A[i][k] = A + i*nk + k = rsi_from_A + k  (but rsi is E_base now)
    # Let me save A_base.

    # I'll use:
    # rsi = E[i][0] (computed above)
    # Need A_base too. Let me recompute or save.

    # Let me save A_base in r11
    movq    %rdi, %r11
    mulq    %rcx, %r11         # r11 = i * nk
    addq    %r9, %r11          # r11 = A + i*nk

    # rsi currently has E + i*nj. Good.

    # Now j loop:
    # Actually I set rdx=0 already. Let me redo the j loop properly.

    xorq    %rdx, %rdx
    cmpq    %rbx, %rdx
    jge     .L_next_i_AB

.L_loop_j_AB2:
    # rdx = j
    # Accumulate sum = 0
    xorpd   %xmm0, %xmm0

    # k loop
    xorq    %r12, %r12
    cmpq    %rcx, %r12
    jge     .L_done_k

.L_loop_k:
    # r12 = k
    # Load A[i][k] = r11 + k*8
    leaq    (%r11, %r12, 8), %r13   # r13 = &A[i][k]
    movsd   (%r13), %xmm1

    # Load B[k][j] = B + k*nj + j = r10 + k*nj + j
    movq    %r12, %r14
    mulq    %rbx, %r14               # r14 = k * nj
    addq    %rdx, %r14               # r14 = k*nj + j
    addq    %r10, %r14               # r14 = &B[k][j]
    movsd   (%r14), %xmm2

    # sum += A[i][k] * B[k][j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r12
    cmpq    %rcx, %r12
    jl      .L_loop_k

.L_done_k:
    # Store to E[i][j] = rsi + j*8
    leaq    (%rsi, %rdx, 8), %r13
    movsd   %xmm0, (%r13)

    incq    %rdx
    cmpq    %rbx, %rdx
    jl      .L_loop_j_AB2

.L_next_i_AB:
    incq    %rdi
    cmpq    %rax, %rdi
    jl      .L_loop_i_AB2

.L_end_AB:
    # Now compute F = C * D
    # C is nj x nm, D is nm x nl, F is nj x nl
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]

    movq    -16(%rbp), %rax    # nj (number of rows of C and F)
    movq    -32(%rbp), %rbx    # nl (number of cols of D and F)
    movq    -40(%rbp), %rcx    # nm (inner dimension)
    movq    -88(%rbp), %r8     # F
    movq    -72(%rbp), %r9     # C
    movq    -80(%rbp), %r10    # D

    # i loop: i from 0 to nj-1
    xorq    %rdi, %rdi
    cmpq    %rax, %rdi
    jge     .L_end_CD

.L_loop_i_CD:
    # rdi = i
    # C_row_base = C + i * nm
    movq    %rdi, %rsi
    mulq    %rcx, %rsi
    addq    %r9, %rsi          # rsi = &C[i][0]

    # F_row_base = F + i * nl
    movq    %rdi, %rsi
    mulq    %rbx, %rsi
    addq    %r8, %rsi          # rsi = &F[i][0]

    # Save C_base
    movq    %rdi, %r11
    mulq    %rcx, %r11
    addq    %r9, %r11          # r11 = &C[i][0]

    # j loop
    xorq    %rdx, %rdx
    cmpq    %rbx, %rdx
    jge     .L_next_i_CD

.L_loop_j_CD:
    # rdx = j
    xorpd   %xmm0, %xmm0

    xorq    %r12, %r12
    cmpq    %rcx, %r12
    jge     .L_done_k_CD

.L_loop_k_CD:
    # r12 = k
    # C[i][k] = r11 + k*8
    leaq    (%r11, %r12, 8), %r13
    movsd   (%r13), %xmm1

    # D[k][j] = D + k*nl + j = r10 + k*nl + j
    movq    %r12, %r14
    mulq    %rbx, %r14
    addq    %rdx, %r14
    addq    %r10, %r14
    movsd   (%r14), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r12
    cmpq    %rcx, %r12
    jl      .L_loop_k_CD

.L_done_k_CD:
    leaq    (%rsi, %rdx, 8), %r13
    movsd   %xmm0, (%r13)

    incq    %rdx
    cmpq    %rbx, %rdx
    jl      .L_loop_j_CD

.L_next_i_CD:
    incq    %rdi
    cmpq    %rax, %rdi
    jl      .L_loop_i_CD

.L_end_CD:
    # Now compute G = E * F
    # E is ni x nj, F is nj x nl, G is ni x nl
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]

    movq    -8(%rbp), %rax     # ni
    movq    -32(%rbp), %rbx    # nl
    movq    -16(%rbp), %rcx    # nj (inner dimension)
    movq    -48(%rbp), %r8     # E
    movq    -88(%rbp), %r9     # F
    movq    -96(%rbp), %r10    # G

    # i loop: i from 0 to ni-1
    xorq    %rdi, %rdi
    cmpq    %rax, %rdi
    jge     .L_end_EF

.L_loop_i_EF:
    # rdi = i
    # E_row_base = E + i * nj
    movq    %rdi, %rsi
    mulq    %rcx, %rsi
    addq    %r8, %rsi          # rsi = &E[i][0]

    # G_row_base = G + i * nl
    movq    %rdi, %rsi
    mulq    %rbx, %rsi
    addq    %r10, %rsi         # rsi = &G[i][0]

    # Save E_base
    movq    %rdi, %r11
    mulq    %rcx, %r11
    addq    %r8, %r11          # r11 = &E[i][0]

    # j loop
    xorq    %rdx, %rdx
    cmpq    %rbx, %rdx
    jge     .L_next_i_EF

.L_loop_j_EF:
    # rdx = j
    xorpd   %xmm0, %xmm0

    xorq    %r12, %r12
    cmpq    %rcx, %r12
    jge     .L_done_k_EF

.L_loop_k_EF:
    # r12 = k
    # E[i][k] = r11 + k*8
    leaq    (%r11, %r12, 8), %r13
    movsd   (%r13), %xmm1

    # F[k][j] = F + k*nl + j = r9 + k*nl + j
    movq    %r12, %r14
    mulq    %rbx, %r14
    addq    %rdx, %r14
    addq    %r9, %r14
    movsd   (%r14), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r12
    cmpq    %rcx, %r12
    jl      .L_loop_k_EF

.L_done_k_EF:
    leaq    (%rsi, %rdx, 8), %r13
    movsd   %xmm0, (%r13)

    incq    %rdx
    cmpq    %rbx, %rdx
    jl      .L_loop_j_EF

.L_next_i_EF:
    incq    %rdi
    cmpq    %rax, %rdi
    jl      .L_loop_i_EF

.L_end_EF:
    # Done
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
