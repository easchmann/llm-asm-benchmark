.text
.globl mm3
.type mm3, @function

# mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
# %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm
# %r9 = E
# stack: A, B, F, C, D, G

mm3:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $80, %rsp

    # Load arguments from stack
    # +8(%rsp): A, +16(%rsp): B, +24(%rsp): F, +32(%rsp): C, +40(%rsp): D, +48(%rsp): G
    # Note: after push, rsp is different. Let me recalculate.
    # Original rsp was rsp0. After 7 pushes and subq 80, new rsp = rsp0 - 56 - 80 = rsp0 - 136
    # So original stack slots are at rsp + 136 + offset
    # A at rsp0+8, which is at new_rsp + 136 - 8 = new_rsp + 128? Let me be careful.
    # Let's just use the original stack pointer. We pushed 7 registers = 56 bytes, then sub 80.
    # So current rsp = orig_rsp - 56 - 80 = orig_rsp - 136
    # orig_rsp + 8 = current_rsp + 136 + 8 = current_rsp + 144 (A)
    # orig_rsp + 16 = current_rsp + 152 (B)
    # orig_rsp + 24 = current_rsp + 160 (F)
    # orig_rsp + 32 = current_rsp + 168 (C)
    # orig_rsp + 40 = current_rsp + 176 (D)
    # orig_rsp + 48 = current_rsp + 184 (G)

    movq    144(%rsp), %r10   # A
    movq    152(%rsp), %r11   # B
    movq    160(%rsp), %r12   # F
    movq    168(%rsp), %r13   # C
    movq    176(%rsp), %r14   # D
    movq    184(%rsp), %r15   # G

    # Save sizes
    movq    %rdi, %r10        # Will overwrite A, let me use different registers
    # Let me redo this more carefully

    # Reload and save to proper registers
    movq    144(%rsp), %r12   # A
    movq    152(%rsp), %r13   # B
    movq    160(%rsp), %r14   # F
    movq    168(%rsp), %r15   # C
    # Need more registers. Let me use the stack for some.

    # Actually, let me restart the register allocation more carefully.
    # I'll save the stack args to memory and reference them.

    # Let me just save all to memory first
    movq    %rdi, -80(%rsp)   # ni
    movq    %rsi, -72(%rsp)   # nj
    movq    %rdx, -64(%rsp)   # nk
    movq    %rcx, -56(%rsp)   # nl
    movq    %r8,  -48(%rsp)   # nm
    movq    %r9,  -40(%rsp)   # E
    movq    144(%rsp), -32(%rsp)  # A
    movq    152(%rsp), -24(%rsp)  # B
    movq    160(%rsp), -16(%rsp)  # F
    movq    168(%rsp), -8(%rsp)   # C

    # D and G will be accessed from stack directly or saved
    # Let me save D and G too
    # I need more space. Let me adjust.

    # Actually, this is getting complex. Let me use a cleaner approach.
    # Save all inputs to local variables on the stack.

    # Let me restart the prologue differently.

    # For now, let me just compute the three phases with scalar code first to get correctness,
    # then optimize. Given the complexity, I'll write a correct but simpler implementation.

    # Phase 1: E = A * B
    # for i in 0..ni: for j in 0..nj: E[i*nj+j] = sum_k A[i*nk+k]*B[k*nj+j]

    # Load sizes
    movq    %rdi, %rax        # ni
    movq    %rsi, %rbx        # nj
    movq    %rdx, %rcx        # nk
    movq    %r9,  %r10        # E

    # Load A and B from stack
    # A is at 144(%rsp), B at 152(%rsp) -- wait, those were wrong after my sub
    # Let me recompute. After 7 pushes (56 bytes) + sub 80, total = 136 bytes below orig rsp.
    # orig rsp + 8 = current rsp + 144? No:
    # current rsp = orig_rsp - 136
    # orig_rsp = current_rsp + 136
    # orig_rsp + 8 = current_rsp + 144  -- this is A
    # orig_rsp + 16 = current_rsp + 152 -- this is B
    # orig_rsp + 24 = current_rsp + 160 -- this is F
    # orig_rsp + 32 = current_rsp + 168 -- this is C
    # orig_rsp + 40 = current_rsp + 176 -- this is D
    # orig_rsp + 48 = current_rsp + 184 -- this is G

    # But I already saved some to -80(%rsp) etc. Let me just reload from those.
    # Actually I clobbered things. Let me redo from scratch with a cleaner approach.

    # Clear and restart with proper setup
    # I'll just write straightforward code

    # Let me save what I need
    # Sizes: ni=%rax, nj=%rbx, nk=%rcx
    # Need nl, nm, E, A, B, F, C, D, G

    # Reload from the saved locations
    # ni was saved at -80(%rsp)
    # But I just overwrote %rax with ni, so that's fine.

    # Let me just load everything fresh from the stack
    # The original stack layout (before any push/sub):
    # [rsp+0]  = return address (from caller's perspective, but we've pushed stuff)
    # Actually in System V, the callee's first arg is in rdi, etc.
    # The 6 stack args were passed by the caller at [rsp+8], [rsp+16], etc. (using the rsp at function entry)
    # At function entry, rsp points to return address.
    # After push %rbp, rsp points to old rbp.
    # etc.

    # This is getting too complex. Let me write a simpler but correct implementation.

    # I'll save all arguments to local variables first, then compute.

    # Let me just use a straightforward scalar implementation for correctness.

    # Save the stack arguments properly
    # At the point after the pushes and sub, let me compute offsets to the original stack args.
    # Original rsp (at entry) = current rsp + 136
    # So original [rsp+8] (A) = current rsp + 144
    # original [rsp+16] (B) = current rsp + 152
    # original [rsp+24] (F) = current rsp + 160
    # original [rsp+32] (C) = current rsp + 168
    # original [rsp+40] (D) = current rsp + 176
    # original [rsp+48] (G) = current rsp + 184

    # I'll save these to local variables in my 80-byte allocation
    movq    144(%rsp), -80(%rsp)   # local A  (offset -80)
    movq    152(%rsp), -72(%rsp)   # local B  (offset -72)
    movq    160(%rsp), -64(%rsp)   # local F  (offset -64)
    movq    168(%rsp), -56(%rsp)   # local C  (offset -56)
    movq    176(%rsp), -48(%rsp)   # local D  (offset -48)
    movq    184(%rsp), -40(%rsp)   # local G  (offset -40)
    movq    %rdi,  -32(%rsp)       # local ni (offset -32)
    movq    %rsi,  -24(%rsp)       # local nj (offset -24)
    movq    %rdx,  -16(%rsp)       # local nk (offset -16)
    movq    %rcx,  -8(%rsp)        # local nl (offset -8)
    movq    %r8,   -88(%rsp)       # local nm (offset -88)
    movq    %r9,   -96(%rsp)       # local E  (offset -96)

    # Now I have all locals. Let me define:
    # ni = -32(%rsp), nj = -24(%rsp), nk = -16(%rsp), nl = -8(%rsp), nm = -88(%rsp)
    # E = -96(%rsp), A = -80(%rsp), B = -72(%rsp), F = -64(%rsp), C = -56(%rsp), D = -48(%rsp), G = -40(%rsp)

    # Phase 1: E = A * B
    # for i = 0; i < ni; i++
    #   for j = 0; j < nj; j++
    #     E[i*nj+j] = 0
    #     for k = 0; k < nk; k++
    #       E[i*nj+j] += A[i*nk+k] * B[k*nj+j]

    movq    -32(%rsp), %rax       # ni
    testq   %rax, %rax
    je      .phase2

.phase1_i:
    movq    %rax, %rcx            # i
    movq    -24(%rsp), %rdx       # nj
    jne     .phase1_j
    decq    %rax
    jg      .phase1_i

.phase1_j:
    movq    %rdx, %r8             # j
    # Compute E[i*nj + j] = 0
    # E base = -96(%rsp)
    movq    -96(%rsp), %r9        # E
    leaq    0(%r9), %r10
    # offset = i * nj + j
    # i is in original rax... wait, I used rax for ni loop. Let me be more careful.

    # Let me redo with cleaner loop variables.
    # I'll use:
    # %rax = i (outer loop counter for phase 1)
    # %rcx = j (middle loop counter)
    # %rdx = k (inner loop counter)
    # %r8, %r9, %r10, %r11, %r12, %r13, %r14, %r15 for pointers

    # Reset
    xorq    %rax, %rax            # i = 0

.phase1_i_loop:
    cmpq    -32(%rsp), %rax
    jae     .phase2

    # i = %rax
    movq    -24(%rsp), %rcx       # nj
    xorq    %r8, %r8              # j = 0

.phase1_j_loop:
    cmpq    %rcx, %r8
    jae     .phase1_i_next

    # j = %r8
    # Initialize E[i*nj + j] = 0
    movq    -96(%rsp), %r9        # E
    movq    %rax, %r10
    imulq   %rcx, %r10            # r10 = i * nj
    addq    %r8, %r10             # r10 = i*nj + j
    movsd   $0.0, 0(%r9, %r10, 8)

    # Inner loop over k
    xorq    %rdx, %rdx            # k = 0
    movq    -16(%rsp), %r11       # nk

.phase1_k_loop:
    cmpq    %r11, %rdx
    jae     .phase1_k_done

    # A[i*nk + k]
    movq    -80(%rsp), %r12       # A
    movq    %rax, %r13
    movq    -16(%rsp), %r14       # nk
    imulq   %r14, %r13            # r13 = i * nk
    addq    %rdx, %r13            # r13 = i*nk + k
    movsd   0(%r12, %r13, 8), %xmm0   # xmm0 = A[i*nk+k]

    # B[k*nj + j]
    movq    -72(%rsp), %r12       # B
    movq    %rdx, %r13
    imulq   %rcx, %r13            # r13 = k * nj
    addq    %r8, %r13             # r13 = k*nj + j
    movsd   0(%r12, %r13, 8), %xmm1   # xmm1 = B[k*nj+j]

    # Multiply and add to E[i*nj+j]
    mulsd   %xmm1, %xmm0
    movsd   0(%r9, %r10, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%r9, %r10, 8)

    incq    %rdx
    jmp     .phase1_k_loop

.phase1_k_done:
    incq    %r8
    jmp     .phase1_j_loop

.phase1_i_next:
    incq    %rax
    jmp     .phase1_i_loop

.phase2:
    # Phase 2: F = C * D
    # for i = 0; i < nj; i++
    #   for j = 0; j < nl; j++
    #     F[i*nl+j] = 0
    #     for k = 0; k < nm; k++
    #       F[i*nl+j] += C[i*nm+k] * D[k*nl+j]

    xorq    %rax, %rax            # i = 0
    movq    -24(%rsp), %rbx       # nj

.phase2_i_loop:
    cmpq    %rbx, %rax
    jae     .phase3

    movq    -8(%rsp), %rcx        # nl
    xorq    %r8, %r8              # j = 0

.phase2_j_loop:
    cmpq    %rcx, %r8
    jae     .phase2_i_next

    # F[i*nl + j] = 0
    movq    -64(%rsp), %r9        # F
    movq    %rax, %r10
    imulq   %rcx, %r10            # r10 = i * nl
    addq    %r8, %r10             # r10 = i*nl + j
    movsd   $0.0, 0(%r9, %r10, 8)

    # Inner loop over k
    xorq    %rdx, %rdx            # k = 0
    movq    -88(%rsp), %r11       # nm

.phase2_k_loop:
    cmpq    %r11, %rdx
    jae     .phase2_k_done

    # C[i*nm + k]
    movq    -56(%rsp), %r12       # C
    movq    %rax, %r13
    movq    -88(%rsp), %r14       # nm
    imulq   %r14, %r13
    addq    %rdx, %r13
    movsd   0(%r12, %r13, 8), %xmm0

    # D[k*nl + j]
    movq    -48(%rsp), %r12       # D
    movq    %rdx, %r13
    imulq   %rcx, %r13            # nl
    addq    %r8, %r13
    movsd   0(%r12, %r13, 8), %xmm1

    mulsd   %xmm1, %xmm0
    movsd   0(%r9, %r10, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%r9, %r10, 8)

    incq    %rdx
    jmp     .phase2_k_loop

.phase2_k_done:
    incq    %r8
    jmp     .phase2_j_loop

.phase2_i_next:
    incq    %rax
    jmp     .phase2_i_loop

.phase3:
    # Phase 3: G = E * F
    # for i = 0; i < ni; i++
    #   for j = 0; j < nl; j++
    #     G[i*nl+j] = 0
    #     for k = 0; k < nj; k++
    #       G[i*nl+j] += E[i*nj+k] * F[k*nl+j]

    xorq    %rax, %rax            # i = 0
    movq    -32(%rsp), %rbx       # ni

.phase3_i_loop:
    cmpq    %rbx, %rax
    jae     .done

    movq    -8(%rsp), %rcx        # nl
    xorq    %r8, %r8              # j = 0

.phase3_j_loop:
    cmpq    %rcx, %r8
    jae     .phase3_i_next

    # G[i*nl + j] = 0
    movq    -40(%rsp), %r9        # G
    movq    %rax, %r10
    imulq   %rcx, %r10
    addq    %r8, %r10
    movsd   $0.0, 0(%r9, %r10, 8)

    # Inner loop over k (up to nj)
    xorq    %rdx, %rdx            # k = 0
    movq    -24(%rsp), %r11       # nj

.phase3_k_loop:
    cmpq    %r11, %rdx
    jae     .phase3_k_done

    # E[i*nj + k]
    movq    -96(%rsp), %r12       # E
    movq    %rax, %r13
    movq    -24(%rsp), %r14       # nj
    imulq   %r14, %r13
    addq    %rdx, %r13
    movsd   0(%r12, %r13, 8), %xmm0

    # F[k*nl + j]
    movq    -64(%rsp), %r12       # F
    movq    %rdx, %r13
    imulq   %rcx, %r13            # nl
    addq    %r8, %r13
    movsd   0(%r12, %r13, 8), %xmm1

    mulsd   %xmm1, %xmm0
    movsd   0(%r9, %r10, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%r9, %r10, 8)

    incq    %rdx
    jmp     .phase3_k_loop

.phase3_k_done:
    incq    %r8
    jmp     .phase3_j_loop

.phase3_i_next:
    incq    %rax
    jmp     .phase3_i_loop

.done:
    addq    $80, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
