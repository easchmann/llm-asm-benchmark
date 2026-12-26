    .text
    .globl mm3
    .type mm3, @function

mm3:
    # Arguments (System V ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # stack: +8 = A, +16 = B, +24 = F, +32 = C, +40 = D, +48 = G

    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r10
    push   %r11

    # Now stack offsets (after 8 pushes = 64 bytes):
    # +8+64 = 72 = A
    # +16+64 = 80 = B
    # +24+64 = 88 = F
    # +32+64 = 96 = C
    # +40+64 = 104 = D
    # +48+64 = 112 = G

    # Load A, B, F, C, D, G from stack
    mov    72(%rsp), %r10      # r10 = A
    mov    80(%rsp), %r11      # r11 = B
    # F is in stack, but we'll load it when needed
    mov    96(%rsp), %r12      # r12 = C
    mov    104(%rsp), %r13     # r13 = D
    mov    112(%rsp), %r14     # r14 = G
    # F address: we need to save it somewhere. Let's use a local.
    # Actually, let me re-examine. We have r10=A, r11=B, r12=C, r13=D, r14=G.
    # F is at 88(%rsp). Let's just load it into a register when needed.

    # Sizes: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    # ============================================================
    # Phase 1: E = A * B
    # A is ni x nk (row-major, nk columns)
    # B is nk x nj (row-major, nj columns)
    # E is ni x nj (row-major, nj columns)
    # ============================================================
    # For each row i of A (i from 0 to ni-1):
    #   For each column j of E (j from 0 to nj-1):
    #     E[i][j] = sum over k of A[i][k] * B[k][j]
    #
    # Vectorized: for each i, we compute a row of E.
    #   row_E = zero
    #   for k = 0 to nk-1:
    #       broadcast A[i][k] to ymm
    #       row_E += A[i][k] * B[k][0..nj]  (vector part)
    #
    # We'll do this with an outer loop over i, and inner loop over k.
    # For each (i,k), we do a vector multiply-add across nj columns.

    # Let me restructure: 
    # for i = 0 to ni-1:
    #   rax = 0  (j accumulator, we'll use vector registers)
    #   zero out the vector accumulators
    #   for k = 0 to nk-1:
    #       load A[i][k] (scalar), broadcast
    #       for j = 0 to nj-1 (vector):
    #           E[i][j] += A[i][k] * B[k][j]
    #
    # Better: for each i:
    #   ymm0 = 0 (accumulator for columns 0..3)
    #   ymm1 = 0 (accumulator for columns 4..7)
    #   ... etc depending on nj
    #   But nj is variable. Let's use a general approach.

    # Simpler approach: for each i:
    #   for j = 0 to nj-1:
    #     acc = 0
    #     for k = 0 to nk-1:
    #       acc += A[i][k] * B[k][j]
    #     E[i][j] = acc
    # This is O(ni * nj * nk) but with scalar loads. We can vectorize over k or over j.
    # Let's vectorize over k (the inner dimension):
    # for i:
    #   for j (in blocks of 4):
    #     acc0 = 0, acc1 = 0, acc2 = 0, acc3 = 0 (or ymm accumulators)
    #     for k in blocks of 4:
    #       load A[i][k..k+3] -> but A is row-major, so A[i][k] is at A + i*nk + k
    #       Actually, for fixed i and j, we access A[i][k] and B[k][j].
    #       A[i][k] for consecutive k is contiguous in memory.
    #       B[k][j] for consecutive k is at B + k*nj + j, stride nj.
    #
    # This is getting complex. Let me use a simpler loop structure.

    # I'll do: for each i:
    #   for each j (scalar or vector of 4):
    #     acc = 0
    #     for each k:
    #       acc += A[i*nk+k] * B[k*nj+j]
    #     E[i*nj+j] = acc

    # Let's use: rax = i, r15 = j, r12 = k
    # Actually, let me just write a straightforward triple loop with AVX for the inner product.

    # Phase 1: E = A * B
    # r15 = i loop counter (0 to ni-1)
    mov    $0, %r15
.Lp1_i:
    cmp    %rdi, %r15
    jae    .Lp1_done
    # r15 = i
    # E row start: r9 + r15 * nj
    mul    %rsi, %r15        # r15 = i * nj
    mov    %r9, %rax         # rax = E row pointer
    add    %r15, %rax        # rax = E + i*nj
    # Zero out E[i][0..nj-1]
    mov    $0, %r13          # r13 = j
    # We'll zero it as we compute, or zero first. Let's zero first.
    # Actually, we accumulate, so we need to zero the accumulators.
    # For each j, we'll have a scalar accumulator. Let's do j loop with vector inner.

    # For this i, we need to compute nj values.
    # Let's loop j from 0 to nj-1, and for each j, do a dot product over k.
    # To use AVX, we can process 4 j's at once? No, the inner loop is over k.
    # Let's do: for each j (scalar):
    #   acc = 0
    #   for k in 0..nk-1:
    #     acc += A[i*nk+k] * B[k*nj+j]
    #   E[i*nj+j] = acc
    #
    # We can vectorize over k: process 4 k's at a time.
    # for j:
    #   ymm0 = 0 (but we need scalar acc, so let's use 4 scalar or 1 ymm)
    #
    # Let me just do scalar for now to keep it correct, then optimize.
    # Actually, let me try: for fixed i, j:
    #   We load A[i*nk + k] and B[k*nj + j] for k = 0..nk-1.
    #   A elements are contiguous (stride 1).
    #   B elements have stride nj.
    #
    # For 4 at a time:
    #   k = 0, 1, 2, 3:
    #   a0 = A[i*nk+0], a1 = A[i*nk+1], a2 = A[i*nk+2], a3 = A[i*nk+3]
    #   b0 = B[0*nj+j], b1 = B[1*nj+j], b2 = B[2*nj+j], b3 = B[3*nj+j]
    #   acc += a0*b0 + a1*b1 + a2*b2 + a3*b3
    #
    # This is a bit messy. Let me just do a clean scalar implementation first.

    mov    $0, %r13          # r13 = j
.Lp1_j:
    cmp    %rsi, %r13
    jae    .Lp1_next_i
    # r13 = j
    # E[i][j] = sum_k A[i*nk+k] * B[k*nj+j]
    mov    $0, %r12          # r12 = k
    xorpd  %xmm0, %xmm0     # acc = 0
.Lp1_k:
    cmp    %rdx, %r12
    jae    .Lp1_store
    # k = r12
    # A[i*nk + k]
    mov    %rdi, %rax
    mov    %rdx, %rcx
    imul   %rcx, %rax        # rax = i * nk  ... wait, r15 is i, but I overwrote it.
    # I need to save i. Let me redo this.

    # Let me restart with a cleaner register allocation.

    # I'll save i in rbx.
    # For phase 1:
    # rbx = i
    # r13 = j  
    # r12 = k
    # r10 = A, r11 = B, r9 = E
    # rdi = ni, rsi = nj, rdx = nk
    # 
    # A[i*nk+k] = A + i*nk + k = r10 + rbx*rdx + r12
    # B[k*nj+j] = B + k*nj + j = r11 + r12*rsi + r13
    # E[i*nj+j] = E + i*nj + j = r9 + rbx*rsi + r13

    # Let me just rewrite the whole thing more carefully.

    jmp    .Lrestart

.Lrestart:
    # Reload sizes to be safe (they're in registers from the start, but let me verify)
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # r10 = A, r11 = B, r12 = C, r13 = D, r14 = G
    # F is at 88(%rsp)

    # Phase 1: E = A * B
    mov    $0, %rbx          # i = 0
.Lp1_i2:
    cmp    %rdi, %rbx
    jae    .Lp1_done
    # i = rbx
    mov    $0, %r13          # j = 0
.Lp1_j2:
    cmp    %rsi, %r13
    jae    .Lp1_next_i2
    # j = r13
    xorpd  %xmm0, %xmm0     # acc = 0
    mov    $0, %r12          # k = 0
.Lp1_k2:
    cmp    %rdx, %r12
    jae    .Lp1_store2
    # k = r12
    # A[i*nk + k]
    mov    %rbx, %rax
    imul   %rdx, %rax        # rax = i * nk
    add    %r12, %rax        # rax = i*nk + k
    mov    %r10, %rcx
    add    %rax, %rcx        # rcx = &A[i][k]
    movsd  (%rcx), %xmm1

    # B[k*nj + j]
    mov    %r12, %rax
    imul   %rsi, %rax        # rax = k * nj
    add    %r13, %rax        # rax = k*nj + j
    mov    %r11, %rcx
    add    %rax, %rcx        # rcx = &B[k][j]
    movsd  (%rcx), %xmm2

    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    inc    %r12
    jmp    .Lp1_k2
.Lp1_store2:
    # E[i*nj + j] = acc
    mov    %rbx, %rax
    imul   %rsi, %rax        # rax = i * nj
    add    %r13, %rax        # rax = i*nj + j
    mov    %r9, %rcx
    add    %rax, %rcx        # rcx = &E[i][j]
    movsd  %xmm0, (%rcx)
    inc    %r13
    jmp    .Lp1_j2
.Lp1_next_i2:
    inc    %rbx
    jmp    .Lp1_i2
.Lp1_done:
    # Done with E = A * B

    # Phase 2: F = C * D
    # C is nj x nm (row-major, nm columns)
    # D is nm x nl (row-major, nl columns)
    # F is nj x nl (row-major, nl columns)
    # r12 = C, r13 = D
    # Load F address
    mov    88(%rsp), %r15     # r15 = F

    mov    $0, %rbx           # i (row of C/F) = 0, goes 0 to nj-1
.Lp2_i:
    cmp    %rsi, %rbx
    jae    .Lp2_done
    mov    $0, %r13           # j (col of D/F) = 0, goes 0 to nl-1
.Lp2_j:
    cmp    %rcx, %r13
    jae    .Lp2_next_i
    # i = rbx, j = r13
    xorpd  %xmm0, %xmm0
    mov    $0, %r12           # k = 0, goes 0 to nm-1
.Lp2_k:
    cmp    %r8, %r12
    jae    .Lp2_store
    # C[i*nm + k]
    mov    %rbx, %rax
    imul   %r8, %rax
    add    %r12, %rax
    mov    %r12, %rcx   # oops, r12 is k and also C. Let me use different registers.
    # I'm reusing r12 for both C and k. Let me fix.

    # Let me use: r12 = C pointer, and use r11 for k? No, r11 = B.
    # Let me save B somewhere or reload. Actually B is no longer needed after phase 1.
    # So r11 is free. Let me use r11 = k.

    # Actually, let me just redo the register plan.
    # After phase 1, B (r11) is no longer needed.
    # Phase 2: C = r12, D = r13, F = r15
    # Phase 3: E = r9, F = r15, G = r14

    # For phase 2, let me use:
    # rbx = i, r13 = j (wait, r13 = D). 
    # I need to reload or use different registers.

    # This is getting tangled. Let me just reload everything from the stack and use a clean set.

    jmp    .Lfix

.Lfix:
    # Reload from stack
    mov    72(%rsp), %r10      # A
    mov    80(%rsp), %r11      # B  
    mov    88(%rsp), %r15      # F
    mov    96(%rsp), %r12      # C
    mov    104(%rsp), %r13     # D
    mov    112(%rsp), %r14     # G
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    # Phase 1: E = A * B  (r10=A, r11=B, r9=E)
    mov    $0, %rbx
.Lp1_i3:
    cmp    %rdi, %rbx
    jae    .Lp1_done3
    mov    $0, %r11       # j
.Lp1_j3:
    cmp    %rsi, %r11
    jae    .Lp1_next_i3
    xorpd  %xmm0, %xmm0
    mov    $0, %r12       # k
.Lp1_k3:
    cmp    %rdx, %r12
    jae    .Lp1_store3
    # A[rbx*rdx + r12]
    mov    %rbx, %rax
    imul   %rdx, %rax
    add    %r12, %rax
    mov    72(%rsp), %rcx
    add    %rax, %rcx
    movsd  (%rcx), %xmm1
    # B[r12*rsi + r11]
    mov    %r12, %rax
    imul   %rsi, %rax
    add    %r11, %rax
    mov    80(%rsp), %rcx
    add    %rax, %rcx
    movsd  (%rcx), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    inc    %r12
    jmp    .Lp1_k3
.Lp1_store3:
    mov    %rbx, %rax
    imul   %rsi, %rax
    add    %r11, %rax
    mov    %r9, %rcx
    add    %rax, %rcx
    movsd  %xmm0, (%rcx)
    inc    %r11
    jmp    .Lp1_j3
.Lp1_next_i3:
    inc    %rbx
    jmp    .Lp1_i3
.Lp1_done3:

    # Phase 2: F = C * D  (r12=C, r13=D, r15=F)
    mov    $0, %rbx       # i, 0 to nj-1
.Lp2_i3:
    cmp    %rsi, %rbx
    jae    .Lp2_done3
    mov    $0, %r11       # j, 0 to nl-1
.Lp2_j3:
    cmp    %rcx, %r11
    jae    .Lp2_next_i3
    xorpd  %xmm0, %xmm0
    mov    $0, %r12       # k, 0 to nm-1  ... r12 is C! Conflict.
    # Use a different register for k. Let's use r13? No, r13=D.
    # Let me use %rax as k temporarily, but I use it for addressing.
    # Let me use %r14? r14=G. 
    # I'll just use a local variable on stack or reorganize.

    # Let me use: for phase 2, save D in r14 temporarily? No.
    # I'll just use %r15 for k? r15=F.
    #
    # Let me just use stack for k. Or better, let me use %r10 (A) since A is not needed in phase 2.
    # A is in r10. After phase 1, A is not needed. So r10 is free.

    # Phase 2: C=r12, D=r13, F=r15, k in r10
    # I need to redo phase 1 without using r10 for A, or reload A.
    # Let me just reload A from stack each time, or save it.

    # This is getting too complicated. Let me just write a clean version with all pointers on the stack or in clearly separated registers.

    # Final plan:
    # Keep all pointers in registers, don't reuse them.
    # r10 = A, r11 = B, r12 = C, r13 = D, r14 = G, r15 = F
    # r9 = E
    # Sizes: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # Loop vars: rbx=i, r11... no, r11=B.
    #
    # I'll use: rbx = outer i, r11 = ... no.
    # Let me use: rbx = i, rbp = j, r12 = k (but r12=C).
    #
    # I think the cleanest is to use the stack for some pointers and dedicated registers for loops.
    # Let me use: rbx=i, rbp=j, r15=k
    # And keep pointers: r10=A, r11=B, r12=C, r13=D, r14=G, r9=E, and F at 88(%rsp)

    # OK let me just commit to this and be very careful.

    jmp    .Lfinal

.Lfinal:
    # Pointers: r10=A, r11=B, r12=C, r13=D, r14=G, r9=E, F=88(%rsp)
    # Sizes: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # Loop: rbx=i, rbp=j, r15=k

    # Phase 1: E = A * B
    mov    $0, %rbx
.Lp1_iF:
    cmp    %rdi, %rbx
    jae    .Lp1_doneF
    mov    $0, %rbp
.Lp1_jF:
    cmp    %rsi, %rbp
    jae    .Lp1_next_iF
    xorpd  %xmm0, %xmm0
    mov    $0, %r15
.Lp1_kF:
    cmp    %rdx, %r15
    jae    .Lp1_storeF
    # A[rbx*rdx + r15]
    mov    %rbx, %rax
    imul   %rdx, %rax
    add    %r15, %rax
    mov    %r10, %rcx
    add    %rax, %rcx
    movsd  (%rcx), %xmm1
    # B[r15*rsi + rbp]
    mov    %r15, %rax
    imul   %rsi, %rax
    add    %rbp, %rax
    mov    %r11, %rcx
    add    %rax, %rcx
    movsd  (%rcx), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    inc    %r15
    jmp    .Lp1_kF
.Lp1_storeF:
    mov    %rbx, %rax
    imul   %rsi, %rax
    add    %rbp, %rax
    mov    %r9, %rcx
    add    %rax, %rcx
    movsd  %xmm0, (%rcx)
    inc    %rbp
    jmp    .Lp1_jF
.Lp1_next_iF:
    inc    %rbx
    jmp    .Lp1_iF
.Lp1_doneF:

    # Phase 2: F = C * D
    # F = 88(%rsp)
    mov    $0, %rbx       # i, 0 to nj-1
.Lp2_iF:
    cmp    %rsi, %rbx
    jae    .Lp2_doneF
    mov    $0, %rbp       # j, 0 to nl-1
.Lp2_jF:
    cmp    %rcx, %rbp
    jae    .Lp2_next_iF
    xorpd  %xmm0, %xmm0
    mov    $0, %r15       # k, 0 to nm-1
.Lp2_kF:
    cmp    %r8, %r15
    jae    .Lp2_storeF
    # C[rbx*r8 + r15]
    mov    %rbx, %rax
    imul   %r8, %rax
    add    %r15, %rax
    mov    %r12, %rcx
    add    %rax, %rcx
    movsd  (%rcx), %xmm1
    # D[r15*rcx + rbp]  ... rcx is used! 
    # I need to save rcx (nl) or reload it.
    # Let me save nl in a register. I'll use r10? No, r10=A.
    # Let me reload nl from... it's in rcx, but I'm using rcx as address.
    # Let me use a different register for the address computation.
    # I'll compute D index in rax, then use a separate mov.

    # D[r15*rcx + rbp]: rcx = nl
    mov    %r15, %rax
    imul   %rcx, %rax     # rax = r15 * rcx = k * nl
    add    %rbp, %rax     # rax = k*nl + j
    mov    %r13, %r11     # r11 = D (reuse, B not needed)
    add    %rax, %r11
    movsd  (%r11), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    inc    %r15
    jmp    .Lp2_kF
.Lp2_storeF:
    # F[rbx*rcx + rbp]
    mov    %rbx, %rax
    imul   %rcx, %rax
    add    %rbp, %rax
    mov    88(%rsp), %r11
    add    %rax, %r11
    movsd  %xmm0, (%r11)
    inc    %rbp
    jmp    .Lp2_jF
.Lp2_next_iF:
    inc    %rbx
    jmp    .Lp2_iF
.Lp2_doneF:

    # Phase 3: G = E * F
    # E = r9, F = 88(%rsp), G = r14
    mov    $0, %rbx       # i, 0 to ni-1
.Lp3_iF:
    cmp    %rdi, %rbx
    jae    .Lp3_doneF
    mov    $0, %rbp       # j, 0 to nl-1
.Lp3_jF:
    cmp    %rcx, %rbp
    jae    .Lp3_next_iF
    xorpd  %xmm0, %xmm0
    mov    $0, %r15       # k, 0 to nj-1
.Lp3_kF:
    cmp    %rsi, %r15
    jae    .Lp3_storeF
    # E[rbx*rsi + r15]
    mov    %rbx, %rax
    imul   %rsi, %rax
    add    %r15, %rax
    mov    %r9, %r11
    add    %rax, %r11
    movsd  (%r11), %xmm1
    # F[r15*rcx + rbp]
    mov    %r15, %rax
    imul   %rcx, %rax
    add    %rbp, %rax
    mov    88(%rsp), %r11
    add    %rax, %r11
    movsd  (%r11), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    inc    %r15
    jmp    .Lp3_kF
.Lp3_storeF:
    # G[rbx*rcx + rbp]
    mov    %rbx, %rax
    imul   %rcx, %rax
    add    %rbp, %rax
    mov    %r14, %r11
    add    %rax, %r11
    movsd  %xmm0, (%r11)
    inc    %rbp
    jmp    .Lp3_jF
.Lp3_next_iF:
    inc    %rbx
    jmp    .Lp3_iF
.Lp3_doneF:

    vzeroupper
    pop    %r11
    pop    %r10
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size mm3, .-mm3
