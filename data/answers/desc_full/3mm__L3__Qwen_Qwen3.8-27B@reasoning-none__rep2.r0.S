# GNU assembler, AT&T syntax, x86-64 Linux
# System V calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %r8  = nm
#   %r9  = E (ni x nj)
#   %r10 = A (ni x nk)
#   %r11 = B (nk x nj)
#   %rsp+8*0 = F (nj x nl)
#   %rsp+8*1 = C (nj x nm)
#   %rsp+8*2 = D (nm x nl)
#   %rsp+8*3 = G (ni x nl)

    .text
    .globl mm3

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbx
    pushq   %rax

    # Load arguments from stack (after saving registers)
    # Original stack frame:
    #   [rbp+0]  = saved rbp
    #   [rbp+8]  = saved r15
    #   [rbp+16] = saved r14
    #   [rbp+24] = saved r13
    #   [rbp+32] = saved r12
    #   [rbp+40] = saved r11
    #   [rbp+48] = saved r10
    #   [rbp+56] = saved rbx
    #   [rbp+64] = saved rax
    #   [rbp+72] = F (originally at %rsp+8*0 before pushes)
    #   [rbp+80] = C
    #   [rbp+88] = D
    #   [rbp+96] = G

    movq    72(%rbp), %r10      # F
    movq    80(%rbp), %r11      # C
    movq    88(%rbp), %r12      # D
    movq    96(%rbp), %r13      # G

    # Now:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = nm
    # %r9  = E
    # %r10 = F
    # %r11 = C
    # %r12 = D
    # %r13 = G
    # %r14 = A (will load)
    # %r15 = B (will load)

    # Save A and B to callee-saved registers
    # We need to re-read them from the original argument positions.
    # Original: A was in %r10, B was in %r11.
    # But we overwrote %r10 and %r11 above.
    # A and B were pushed, so they're on the stack.
    # Let's re-read from the saved values.

    # Actually, A and B were in %r10 and %r11 originally.
    # We pushed %r11 (which had B) and %r10 (which had A).
    # So:
    #   [rbp+40] = saved %r11 = B
    #   [rbp+48] = saved %r10 = A

    movq    48(%rbp), %r14      # A
    movq    40(%rbp), %r15      # B

    # Now we have:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = nm
    # %r9  = E  (ni x nj scratch)
    # %r10 = F  (nj x nl scratch)
    # %r11 = C  (nj x nm)
    # %r12 = D  (nm x nl)
    # %r13 = G  (ni x nl output)
    # %r14 = A  (ni x nk)
    # %r15 = B  (nk x nj)

    # Compute G = (A*B) * (C*D)
    # E = A * B  (ni x nj)
    # F = C * D  (nj x nl)
    # G = E * F  (ni x nl)

    # =====================
    # E = A * B
    # E is ni x nj
    # A is ni x nk
    # B is nk x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # =====================
    movq    %rdi, %rax          # ni
    cmpq    $1, %rax
    je      .skip_E_B           # if ni == 0 skip (but sizes >= 1)
.L_E_outer:
    movq    %rsi, %rbx          # nj
    xorq    %r14d, %r14d        # i = 0
.L_E_i:
    cmpq    %rax, %r14
    jge     .E_done_i
    # i = %r14
    xorq    %rbx, %rbx          # j = 0
.L_E_j:
    cmpq    %rsi, %rbx
    jge     .E_next_i
    # j = %rbx
    # Compute E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    xorpd   %xmm1               # accumulator = 0.0
    xorq    %r11, %r11          # k = 0
.L_E_k:
    cmpq    %rdx, %r11
    jge     .E_store
    # k = %r11
    # A[i][k] is at A + i*nk + k
    # B[k][j] is at B + k*nj + j
    leaq    (%r14, %rdx, 1), %rax  # i + k  (temp, we'll compute properly)
    # Actually: index in A = i * nk + k
    imulq   %rdx, %r14, %rax     # rax = i * nk
    addq    %r11, %rax            # rax = i * nk + k
    leaq    (%r14, %rax, 1), %rax # rax = &A[i][k]
    movsd   (%rax), %xmm2

    # B[k][j]: index = k * nj + j
    imulq   %rsi, %r11, %rbx      # rbx = k * nj
    addq    %r15, %rbx            # wait, this is wrong
    # Let me redo this more carefully.

    # Let me restart the inner loop computation with cleaner register usage.

    # I'll use a different approach. Let me reload and be careful.

    # Actually, let me just write it out properly.

    # For A[i][k]: pointer = r14 + (i * nk + k) * 8
    # For B[k][j]: pointer = r15 + (k * nj + j) * 8

    # Let me use registers more carefully.

    # Save i, j, k on stack or use other registers.
    # We have: %r14 = i, %rbx = j (but we used %rbx for loop), %r11 = k

    # Let me use:
    # %r14 = i
    # %rbx = j
    # %r11 = k
    # %rdx = nk
    # %rsi = nj
    # %r14 = A base
    # %r15 = B base
    # But wait, %r14 was A base, now I'm using it for i. Let me restructure.

    # Let me start over with a cleaner register plan.

    # I'll put the whole thing in a cleaner way.

    # Let me scrap the current approach and rewrite from scratch with better planning.

    # Since I've already pushed registers and set up, let me just continue
    # but be very careful. Let me restart the computation section.

    # Actually, let me just write the whole function cleanly.

    .L_restart:
    # I'll just emit the correct code from here.

    # Let me define:
    # %r14 = ni
    # %rbx = nj
    # %r12 = nk
    # %r13 = nl
    # %r15 = nm
    # %r11 = E
    # %r10 = F
    # %r9  = A
    # %r8  = B
    # %rcx = C
    # %rdx = D
    # %rsi = G

    # This is getting messy. Let me just write the final clean version.

    popq    %rax
    popq    %rbx
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

# Let me restart completely with a clean implementation.

    .text
    .globl mm3

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $32, %rsp           # some local space if needed

    # Reload arguments (they were clobbered by pushes of r10, r11 which held A, B)
    # Original System V args:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm, %r9 = E
    # %r10 = A, %r11 = B, [rsp] = F, [rsp+8] = C, [rsp+16] = D, [rsp+24] = G
    # But we've pushed registers, so stack is different.

    # Let me just use different strategy: save all args to local vars first.

    # Actually, the cleanest approach:
    # The arguments passed in registers rdi, rsi, rdx, rcx, r8, r9, r10, r11
    # and on stack: F, C, D, G (4 more, so 12 total args)
    # We push 8 registers (rbp, rbx, r12-r15, r10, r11) = 8 pushes = 64 bytes
    # Plus subq $32 = 32 bytes
    # Total stack frame = 96 bytes from original rsp

    # Original args on stack were at:
    #   [original_rsp+0]  = F
    #   [original_rsp+8]  = C
    #   [original_rsp+16] = D
    #   [original_rsp+24] = G

    # Now rsp has moved down by 64 (pushes) + 32 (subq) = 96
    # So original_rsp = current_rsp + 96
    # F is at [rbp + 8*8 + ... ] hmm, let me just compute.

    # After push rbp and mov, rbp = original_rsp + 8 (saved rbp is there)
    # Actually, pushq %rbp pushes old rbp, then movq %rsp, %rbp sets rbp to point to saved rbp.
    # So rbp = address of saved rbp = original_rsp + 8
    # Wait no: pushq %rbp decrements rsp by 8 and stores old rbp. Then movq %rsp, %rbp.
    # So rbp = new rsp = original_rsp - 8 + 8 = original_rsp? No.
    # Original rsp = R. pushq %rbp: rsp = R-8, [R-8] = old rbp. movq %rsp, %rbp: rbp = R-8.
    # Then 7 more pushes: rsp = R-8-56 = R-64.
    # subq $32, %rsp: rsp = R-96.
    # So rbp = R-8.
    # Original stack args at [R+0], [R+8], [R+16], [R+24].
    # R = rbp + 8.
    # So F = [rbp+8], C = [rbp+16], D = [rbp+24], G = [rbp+32].

    # Let me verify: rbp = R-8. R = rbp+8.
    # [R] = [rbp+8] = F. Yes.

    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    # %r8 = nm, %r9 = E, %r10 = A, %r11 = B were in registers but r10, r11 got clobbered by push?
    # No! Push doesn't clobber the register, it saves the old value. The register still holds the value.
    # So %r8, %r9, %r10, %r11 still hold nm, E, A, B.

    movq    %r8, %rbx           # nm
    movq    %r9, %rax           # E - wait, let me use %rax temporarily
    # Actually let me keep things in registers:
    # %r12 = ni
    # %r13 = nj
    # %r14 = nk
    # %r15 = nl
    # %rbx = nm
    # %r8  = nm (still) - conflict with rbx! Let me use rbx for nm and be careful.
    # %r9  = E
    # %r10 = A
    # %r11 = B
    # F = [rbp+8], C = [rbp+16], D = [rbp+24], G = [rbp+32]

    # Let me load F, C, D, G into registers too for convenience.
    movq    8(%rbp), %rax       # F - but I want to keep E in a register
    # Hmm, let me just use memory accesses for F, C, D, G or load into unused regs.
    # We have %rax, %rcx, %rdx, %rsi, %rdi available (rdi,rsi,rdx,rcx had args).
    # Let me use:
    # %rdi = F
    # %rsi = C
    # %rdx = D
    # %rcx = G

    movq    8(%rbp), %rdi       # F
    movq    16(%rbp), %rsi      # C
    movq    24(%rbp), %rdx      # D
    movq    32(%rbp), %rcx      # G

    # Now:
    # %r12 = ni
    # %r13 = nj
    # %r14 = nk
    # %r15 = nl
    # %rbx = nm
    # %r8  = nm (redundant)
    # %r9  = E
    # %r10 = A
    # %r11 = B
    # %rdi = F
    # %rsi = C
    # %rdx = D
    # %rcx = G

    # E = A * B  (ni x nj)
    # A is ni x nk, B is nk x nj
    # G = E * F  (ni x nl)
    # C is nj x nm, D is nm x nl, F = C * D (nj x nl)

    # ===========================
    # Compute E = A * B
    # ===========================
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # A row i starts at A + i*nk
    # B row k starts at B + k*nj

    xorq    %r11, %r11          # i = 0 (using r11 temporarily for loop var i)
    # Wait, r11 = B. Let me use different loop vars.
    # Let me use:
    # %rax for loop counter i
    # %rbx for... no, rbx = nm.
    # This is getting complex. Let me use a cleaner register allocation.

    # Final register plan:
    # %r12 = ni
    # %r13 = nj
    # %r14 = nk
    # %r15 = nl
    # %rbx = nm
    # %r9  = E
    # %r10 = A
    # %r11 = B
    # %rdi = F
    # %rsi = C
    # %rdx = D
    # %rcx = G

    # Loop vars (temporary):
    # Use %rax, %r8, %r11 for outer/inner loop counters, but be careful.

    # Let me just use the stack or be very careful.
    # I'll use:
    # %rax = i (outer loop for E, G)
    # %r8  = j (inner loop)
    # %r11 = k (innermost loop) - but r11 = B!
    # OK let me push r11, use it as loop var, pop later. Or use a different reg.

    # You know what, let me just use %r11 for the innermost k loop and save/restore B.
    # Or better: use the fact that we have %rax, %rcx (but rcx=G), %rdx (rdx=D), %rsi (rsi=C), %rdi (rdi=F), %r8, %r11, %r12 (r12=ni), etc.

    # Let me just carefully use:
    # For E computation:
    #   i: %rax, 0 to ni-1
    #   j: %r8,  0 to nj-1
    #   k: %r11, 0 to nk-1  (save B first)

    movq    %r11, %r11          # r11 = B, we'll save it
    pushq   %r11                # save B
    # Now use r11 for k loop

    xorq    %rax, %rax          # i = 0
.L_E_i_loop:
    cmpq    %r12, %rax
    jge     .E_done
    # i = %rax
    xorq    %r8, %r8            # j = 0
.L_E_j_loop:
    cmpq    %r13, %r8
    jge     .E_next_i
    # j = %r8
    # Compute E[i][j]
    xorpd   %xmm0               # acc = 0
    xorq    %r11, %r11          # k = 0
.L_E_k_loop:
    cmpq    %r14, %r11
    jge     .E_store_elem
    # k = %r11
    # A[i][k] = *(A + i*nk + k)
    # B[k][j] = *(B + k*nj + j)
    imulq   %r14, %rax, %r9     # r9 = i * nk  (clobbers r9=E! save it)
    # Oops. Let me save E.

    # This is getting really messy with register conflicts. Let me take a completely different approach.
    # I'll spill values to the stack when needed.

    popq    %r11                # restore B
    # Let me restart the computation with a cleaner approach using memory for temporaries.

    # New strategy: use stack slots for loop variables and temp values.
    # Allocate some stack space for: i, j, k, and a few temp pointers/values.

    subq    $128, %rsp          # more stack space

    # Save key values to stack:
    # [rsp+0]  = ni   (r12)
    # [rsp+8]  = nj   (r13)
    # [rsp+16] = nk   (r14)
    # [rsp+24] = nl   (r15)
    # [rsp+32] = nm   (rbx)
    # [rsp+40] = E    (r9)
    # [rsp+48] = A    (r10)
    # [rsp+56] = B    (r11)
    # [rsp+64] = F    (rdi)
    # [rsp+72] = C    (rsi)
    # [rsp+80] = D    (rdx)
    # [rsp+88] = G    (rcx)
    # [rsp+96] = i
    # [rsp+104] = j
    # [rsp+112] = k
    # [rsp+120] = temp

    movq    %r12, (%rsp)
    movq    %r13, 8(%rsp)
    movq    %r14, 16(%rsp)
    movq    %r15, 24(%rsp)
    movq    %rbx, 32(%rsp)
    movq    %r9,  40(%rsp)
    movq    %r10, 48(%rsp)
    movq    %r11, 56(%rsp)
    movq    %rdi, 64(%rsp)
    movq    %rsi, 72(%rsp)
    movq    %rdx, 80(%rsp)
    movq    %rcx, 88(%rsp)

    # Now use free registers for loop variables:
    # %rax = i
    # %rbx = j
    # %rcx = k
    # Others available for addresses/computation.

    # ===========================
    # E = A * B
    # ===========================
    xorq    %rax, %rax          # i = 0
.L_ei:
    movq    (%rsp), %rdi
    cmpq    %rdi, %rax
    jge     .e_done
    # i = %rax
    xorq    %rbx, %rbx          # j = 0
.L_ej:
    movq    8(%rsp), %rsi
    cmpq    %rsi, %rbx
    jge     .e_ni
    # j = %rbx
    # E[i][j] = sum_{k} A[i][k] * B[k][j]
    xorpd   %xmm0               # acc
    xorq    %rcx, %rcx          # k = 0
.L_ek:
    movq    16(%rsp), %rdx
    cmpq    %rdx, %rcx
    jge     .e_store
    # k = %rcx
    # A[i][k]: ptr = A + (i*nk + k)*8
    # B[k][j]: ptr = B + (k*nj + j)*8
    movq    48(%rsp), %r10      # A
    imulq   %rdx, %rax, %r8     # r8 = i * nk
    addq    %rcx, %r8, %r8      # r8 = i*nk + k  -- wait, AT&T syntax: addq src, dst
    # Actually: addq %rcx, %r8
    addq    %rcx, %r8
    leaq    (%r10, %r8, 8), %r10 # r10 = &A[i][k]
    movsd   (%r10), %xmm1

    movq    56(%rsp), %r11      # B
    movq    8(%rsp), %rsi       # nj
    imulq   %rsi, %rcx, %r9     # r9 = k * nj
    addq    %rbx, %r9           # r9 = k*nj + j
    leaq    (%r11, %r9, 8), %r11 # r11 = &B[k][j]
    movsd   (%r11), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_ek
.e_store:
    # Store E[i][j] = %xmm0
    movq    40(%rsp), %r9       # E
    movq    8(%rsp), %rsi       # nj
    imulq   %rsi, %rax, %r8     # r8 = i * nj
    addq    %rbx, %r8           # r8 = i*nj + j
    leaq    (%r9, %r8, 8), %r9
    movsd   %xmm0, (%r9)
    incq    %rbx
    jmp     .L_ej
.e_ni:
    incq    %rax
    jmp     .L_ei
.e_done:

    # ===========================
    # F = C * D
    # F is nj x nl
    # C is nj x nm, D is nm x nl
    # F[j][l] = sum_{m=0}^{nm-1} C[j][m] * D[m][l]
    # ===========================
    xorq    %rax, %rax          # j = 0 (row of F/C)
.L_fj:
    movq    8(%rsp), %rsi       # nj
    cmpq    %rsi, %rax
    jge     .f_done
    # j = %rax
    xorq    %rbx, %rbx          # l = 0 (col of F/D)
.L_fl:
    movq    24(%rsp), %rsi      # nl
    cmpq    %rsi, %rbx
    jge     .f_nj
    # l = %rbx
    # F[j][l] = sum_{m} C[j][m] * D[m][l]
    xorpd   %xmm0               # acc
    xorq    %rcx, %rcx          # m = 0
.L_fm:
    movq    32(%rsp), %rsi      # nm
    cmpq    %rsi, %rcx
    jge     .f_store
    # m = %rcx
    # C[j][m]: ptr = C + (j*nm + m)*8
    # D[m][l]: ptr = D + (m*nl + l)*8
    movq    72(%rsp), %r11      # C
    movq    32(%rsp), %rsi      # nm
    imulq   %rsi, %rax, %r8     # r8 = j * nm
    addq    %rcx, %r8           # r8 = j*nm + m
    leaq    (%r11, %r8, 8), %r11 # r11 = &C[j][m]
    movsd   (%r11), %xmm1

    movq    80(%rsp), %r10      # D
    movq    24(%rsp), %rsi      # nl
    imulq   %rsi, %rcx, %r9     # r9 = m * nl
    addq    %rbx, %r9           # r9 = m*nl + l
    leaq    (%r10, %r9, 8), %r10 # r10 = &D[m][l]
    movsd   (%r10), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_fm
.f_store:
    # Store F[j][l] = %xmm0
    movq    64(%rsp), %rdi      # F
    movq    24(%rsp), %rsi      # nl
    imulq   %rsi, %rax, %r8     # r8 = j * nl
    addq    %rbx, %r8           # r8 = j*nl + l
    leaq    (%rdi, %r8, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rbx
    jmp     .L_fl
.f_nj:
    incq    %rax
    jmp     .L_fj
.f_done:

    # ===========================
    # G = E * F
    # G is ni x nl
    # E is ni x nj, F is nj x nl
    # G[i][l] = sum_{j=0}^{nj-1} E[i][j] * F[j][l]
    # ===========================
    xorq    %rax, %rax          # i = 0
.L_gi:
    movq    (%rsp), %rsi        # ni
    cmpq    %rsi, %rax
    jge     .g_done
    # i = %rax
    xorq    %rbx, %rbx          # l = 0
.L_gl:
    movq    24(%rsp), %rsi      # nl
    cmpq    %rsi, %rbx
    jge     .g_ni
    # l = %rbx
    # G[i][l] = sum_{j} E[i][j] * F[j][l]
    xorpd   %xmm0               # acc
    xorq    %rcx, %rcx          # j = 0
.L_gj:
    movq    8(%rsp), %rsi       # nj
    cmpq    %rsi, %rcx
    jge     .g_store
    # j = %rcx
    # E[i][j]: ptr = E + (i*nj + j)*8
    # F[j][l]: ptr = F + (j*nl + l)*8
    movq    40(%rsp), %r10      # E
    movq    8(%rsp), %rsi       # nj
    imulq   %rsi, %rax, %r8     # r8 = i * nj
    addq    %rcx, %r8           # r8 = i*nj + j
    leaq    (%r10, %r8, 8), %r10 # r10 = &E[i][j]
    movsd   (%r10), %xmm1

    movq    64(%rsp), %r11      # F
    movq    24(%rsp), %rsi      # nl
    imulq   %rsi, %rcx, %r9     # r9 = j * nl
    addq    %rbx, %r9           # r9 = j*nl + l
    leaq    (%r11, %r9, 8), %r11 # r11 = &F[j][l]
    movsd   (%r11), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L_gj
.g_store:
    # Store G[i][l] = %xmm0
    movq    88(%rsp), %rcx      # G
    movq    24(%rsp), %rsi      # nl
    imulq   %rsi, %rax, %r8     # r8 = i * nl
    addq    %rbx, %r8           # r8 = i*nl + l
    leaq    (%rcx, %r8, 8), %rcx
    movsd   %xmm0, (%rcx)
    incq    %rbx
    jmp     .L_gl
.g_ni:
    incq    %rax
    jmp     .L_gi
.g_done:

    addq    $128, %rsp
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# The code above has issues with the restart. Let me just provide a clean version.

    .text
    .globl mm3

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $160, %rsp

    # Save all arguments to stack
    # Stack layout (from rsp):
    # [rsp+0]  = ni
    # [rsp+8]  = nj
    # [rsp+16] = nk
    # [rsp+24] = nl
    # [rsp+32] = nm
    # [rsp+40] = E
    # [rsp+48] = A
    # [rsp+56] = B
    # [rsp+64] = F
    # [rsp+72] = C
    # [rsp+80] = D
    # [rsp+88] = G
    # [rsp+96..127] = temps for i, j, k (3 slots of 8 bytes each = 24, use 32 for alignment)
    # [rsp+128] = temp1
    # [rsp+136] = temp2

    movq    %rdi, (%rsp)        # ni
    movq    %rsi, 8(%rsp)       # nj
    movq    %rdx, 16(%rsp)      # nk
    movq    %rcx, 24(%rsp)      # nl
    movq    %r8,  32(%rsp)      # nm
    movq    %r9,  40(%rsp)      # E
    movq    %r10, 48(%rsp)      # A
    movq    %r11, 56(%rsp)      # B
    # F, C, D, G from original stack (before our pushes)
    # Original rsp was rbp+8+... let me compute.
    # After push rbp, mov rbp, then 7 pushes, then subq $160.
    # rbp = original_rsp - 8 + 8 = ... 
    # Actually: original_rsp = R
    # pushq %rbp: rsp = R-8, rbp = R-8
    # 7 pushes: rsp = R-8-56 = R-64
    # subq $160, %rsp: rsp = R-64-160 = R-224
    # Original stack args at R+0, R+8, R+16, R+24
    # R = rbp + 8
    # So F = [rbp+8], C = [rbp+16], D = [rbp+24], G = [rbp+32]
    movq    8(%rbp), 64(%rsp)   # F
    movq    16(%rbp), 72(%rsp)  # C
    movq    24(%rbp), 80(%rsp)  # D
    movq    32(%rbp), 88(%rsp)  # G

    # ===========================
    # E = A * B
    # ===========================
    xorq    %rax, %rax          # i = 0
.e_i:
    movq    (%rsp), %rdi
    cmpq    %rdi, %rax
    jge     .e_done
    xorq    %rbx, %rbx          # j = 0
.e_j:
    movq    8(%rsp), %rsi
    cmpq    %rsi, %rbx
    jge     .e_ni
    xorpd   %xmm0
    xorq    %rcx, %rcx          # k = 0
.e_k:
    movq    16(%rsp), %rdx
    cmpq    %rdx, %rcx
    jge     .e_st
    # A[i][k]
    movq    48(%rsp), %r10
    movq    16(%rsp), %r8
    imulq   %r8, %rax, %r8
    addq    %rcx, %r8
    leaq    (%r10, %r8, 8), %r10
    movsd   (%r10), %xmm1
    # B[k][j]
    movq    56(%rsp), %r11
    movq    8(%rsp), %r9
    imulq   %r9, %rcx, %r9
    addq    %rbx, %r9
    leaq    (%r11, %r9, 8), %r11
    movsd   (%r11), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .e_k
.e_st:
    movq    40(%rsp), %r9
    movq    8(%rsp), %rsi
    imulq   %rsi, %rax, %r8
    addq    %rbx, %r8
    leaq    (%r9, %r8, 8), %r9
    movsd   %xmm0, (%r9)
    incq    %rbx
    jmp     .e_j
.e_ni:
    incq    %rax
    jmp     .e_i
.e_done:

    # ===========================
    # F = C * D
    # ===========================
    xorq    %rax, %rax          # j = 0
.f_j:
    movq    8(%rsp), %rsi
    cmpq    %rsi, %rax
    jge     .f_done
    xorq    %rbx, %rbx          # l = 0
.f_l:
    movq    24(%rsp), %rsi
    cmpq    %rsi, %rbx
    jge     .f_nj
    xorpd   %xmm0
    xorq    %rcx, %rcx          # m = 0
.f_m:
    movq    32(%rsp), %rsi
    cmpq    %rsi, %rcx
    jge     .f_st
    # C[j][m]
    movq    72(%rsp), %r11
    movq    32(%rsp), %r8
    imulq   %r8, %rax, %r8
    addq    %rcx, %r8
    leaq    (%r11, %r8, 8), %r11
    movsd   (%r11), %xmm1
    # D[m][l]
    movq    80(%rsp), %r10
    movq    24(%rsp), %r9
    imulq   %r9, %rcx, %r9
    addq    %rbx, %r9
    leaq    (%r10, %r9, 8), %r10
    movsd   (%r10), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .f_m
.f_st:
    movq    64(%rsp), %rdi
    movq    24(%rsp), %rsi
    imulq   %rsi, %rax, %r8
    addq    %rbx, %r8
    leaq    (%rdi, %r8, 8), %rdi
    movsd   %xmm0, (%rdi)
    incq    %rbx
    jmp     .f_l
.f_nj:
    incq    %rax
    jmp     .f_j
.f_done:

    # ===========================
    # G = E * F
    # ===========================
    xorq    %rax, %rax          # i = 0
.g_i:
    movq    (%rsp), %rsi
    cmpq    %rsi, %rax
    jge     .g_done
    xorq    %rbx, %rbx          # l = 0
.g_l:
    movq    24(%rsp), %rsi
    cmpq    %rsi, %rbx
    jge     .g_ni
    xorpd   %xmm0
    xorq    %rcx, %rcx          # j = 0
.g_j:
    movq    8(%rsp), %rsi
    cmpq    %rsi, %rcx
    jge     .g_st
    # E[i][j]
    movq    40(%rsp), %r10
    movq    8(%rsp), %r8
    imulq   %r8, %rax, %r8
    addq    %rcx, %r8
    leaq    (%r10, %r8, 8), %r10
    movsd   (%r10), %xmm1
    # F[j][l]
    movq    64(%rsp), %r11
    movq    24(%rsp), %r9
    imulq   %r9, %rcx, %r9
    addq    %rbx, %r9
    leaq    (%r11, %r9, 8), %r11
    movsd   (%r11), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .g_j
.g_st:
    movq    88(%rsp), %rcx
    movq    24(%rsp), %rsi
    imulq   %rsi, %rax, %r8
    addq    %rbx, %r8
    leaq    (%rcx, %r8, 8), %rcx
    movsd   %xmm0, (%rcx)
    incq    %rbx
    jmp     .g_l
.g_ni:
    incq    %rax
    jmp     .g_i
.g_done:

    addq    $160, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
