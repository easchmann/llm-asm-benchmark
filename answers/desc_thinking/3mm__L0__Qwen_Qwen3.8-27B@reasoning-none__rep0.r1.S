.section .text
.globl mm3
.type mm3, @function

mm3:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    movq    %rdi, %r15
    movq    %rsi, %r14
    movq    %rdx, %r13
    movq    %rcx, %r12
    movq    %r8,  %rbx
    movq    %r9,  %r11
    movq    %r10, %r10
    # rdi=E, rsi=A, rdx=B, rcx=F, r8=C, r9=D, r10=G
    # but we saved r8 to rbx, so:
    # Actually let me re-read the calling convention:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm
    # %r9  = E, %r10 = A, next on stack: B, F, C, D, G

    movq    24(%rsp), %r9   # E
    movq    32(%rsp), %r10  # A
    movq    40(%rsp), %r11  # B
    movq    48(%rsp), %r12  # F
    movq    56(%rsp), %r13  # C
    movq    64(%rsp), %r14  # D
    movq    72(%rsp), %rbx  # G

    # Wait, I need to be more careful. Let me redo the register assignments.
    # The 5 sizes are in %rdi, %rsi, %rdx, %rcx, %r8
    # The 7 pointers are: %r9, %r10, then 5 on stack
    # Stack at entry (after pushq instructions):
    # We pushed: r15, r14, r13, r12, rbx -> 5*8=40 bytes
    # Before pushes, the stack had the 7th, 6th, 5th, 4th, 3rd args at (%rsp+8), (%rsp+16), (%rsp+24), (%rsp+32), (%rsp+40)
    # But we already pushed 5 registers, so the original stack pointer is at %rsp+40
    # Let me use a cleaner approach.

    # Let me restart with a cleaner approach.
    # I'll just use the stack carefully.

    # At function entry (before any pushes), the arguments are:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = nm
    # %r9  = E
    # %r10 = A
    # (%rsp+8)  = B
    # (%rsp+16) = F
    # (%rsp+24) = C
    # (%rsp+32) = D
    # (%rsp+40) = G

    # Since we've already pushed 5 registers, the current %rsp points to saved rbx.
    # The original %rsp was at %rsp + 40 (5*8 bytes)
    # So B is at %rsp + 40 + 8 = %rsp + 48
    # F is at %rsp + 56
    # C is at %rsp + 64
    # D is at %rsp + 72
    # G is at %rsp + 80

    # Let me reload everything properly.
    movq    48(%rsp), %r11  # B
    movq    56(%rsp), %r12  # F
    movq    64(%rsp), %r13  # C
    movq    72(%rsp), %r14  # D
    movq    80(%rsp), %rbx  # G

    # So now:
    # r15 = ni
    # r14 = nj  -- wait, I used r14 for D. Conflict!

    # Let me redo register allocation more carefully.
    # I'll save sizes and pointers to stack and use temporary registers.

    # Actually, let me just save all 12 values to the stack and load from there.

    # Let me redo this completely.

mm3:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $16, %rsp   # additional space for alignment/scratch

    # Save arguments to stack
    # Current %rsp points to saved rbx
    # Let me just store to specific stack locations
    # I'll use (%rsp) through (%rsp+15*8) for 16 slots

    # The original argument stack (before pushes) had pointers at offsets 8,16,24,32,40 from original rsp
    # Original rsp = current rsp + 5*8 + 16 = current rsp + 56

    movq    %rdi, (%rsp)      # ni
    movq    %rsi, 8(%rsp)     # nj
    movq    %rdx, 16(%rsp)    # nk
    movq    %rcx, 24(%rsp)    # nl
    movq    %r8,  32(%rsp)    # nm
    movq    %r9,  40(%rsp)    # E
    movq    %r10, 48(%rsp)    # A
    movq    56(%rsp), 56(%rsp)  # B (from original stack: 56 = 5*8+16+8? let me compute)
    # Hmm, this is getting confusing. Let me just read from the correct offsets.

    # At entry, before any pushes:
    # rsp+0: return address (not used yet)
    # rsp+8: B
    # rsp+16: F
    # rsp+24: C
    # rsp+32: D
    # rsp+40: G

    # After pushing 5 registers (r15,r14,r13,r12,rbx) and subq $16:
    # current_rsp = original_rsp - 40 - 16 = original_rsp - 56
    # So original_rsp = current_rsp + 56
    # B is at original_rsp + 8 = current_rsp + 64
    # F is at original_rsp + 16 = current_rsp + 72
    # C is at original_rsp + 24 = current_rsp + 80
    # D is at original_rsp + 32 = current_rsp + 88
    # G is at original_rsp + 40 = current_rsp + 96

    movq    64(%rsp), 56(%rsp)  # B
    movq    72(%rsp), 64(%rsp)  # F
    movq    80(%rsp), 72(%rsp)  # C
    movq    88(%rsp), 80(%rsp)  # D
    movq    96(%rsp), 88(%rsp)  # G

    # Stack layout from (%rsp):
    # 0:  ni
    # 8:  nj
    # 16: nk
    # 24: nl
    # 32: nm
    # 40: E
    # 48: A
    # 56: B
    # 64: F
    # 72: C
    # 80: D
    # 88: G

    # ===== Step 1: E = A*B =====
    xorq    %r15, %r15
    .L1i:
    cmpq    0(%rsp), %r15
    jge     .L1end
    xorq    %r14, %r14
    .L1j:
    cmpq    8(%rsp), %r14
    jge     .L1iend
    # compute &E[i*nj+j]
    movq    %r15, %r12
    movq    8(%rsp), %r13
    imulq   %r13, %r12
    addq    %r14, %r12
    salq    $3, %r12
    movq    40(%rsp), %r13
    addq    %r13, %r12
    # zero init
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r12)
    # inner loop
    xorq    %r13, %r13
    .L1k:
    cmpq    16(%rsp), %r13
    jge     .L1jend
    # &A[i*nk+k]
    movq    %r15, %r11
    movq    16(%rsp), %rbx
    imulq   %rbx, %r11
    addq    %r13, %r11
    salq    $3, %r11
    movq    48(%rsp), %rbx
    addq    %rbx, %r11
    movsd   (%r11), %xmm0
    # &B[k*nj+j]
    movq    %r13, %r11
    movq    8(%rsp), %rbx
    imulq   %rbx, %r11
    addq    %r14, %r11
    salq    $3, %r11
    movq    56(%rsp), %rbx
    addq    %rbx, %r11
    movsd   (%r11), %xmm1
    mulsd   %xmm1, %xmm0
    # add to E
    movsd   (%r12), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r12)
    incq    %r13
    jmp     .L1k
    .L1jend:
    incq    %r14
    jmp     .L1j
    .L1iend:
    incq    %r15
    jmp     .L1i
    .L1end:

    # ===== Step 2: F = C*D =====
    xorq    %r15, %r15
    .L2i:
    cmpq    8(%rsp), %r15
    jge     .L2end
    xorq    %r14, %r14
    .L2j:
    cmpq    24(%rsp), %r14
    jge     .L2iend
    # &F[i*nl+j]
    movq    %r15, %r12
    movq    24(%rsp), %r13
    imulq   %r13, %r12
    addq    %r14, %r12
    salq    $3, %r12
    movq    64(%rsp), %r13
    addq    %r13, %r12
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r12)
    # inner loop
    xorq    %r13, %r13
    .L2k:
    cmpq    32(%rsp), %r13
    jge     .L2jend
    # &C[i*nm+k]
    movq    %r15, %r11
    movq    32(%rsp), %rbx
    imulq   %rbx, %r11
    addq    %r13, %r11
    salq    $3, %r11
    movq    72(%rsp), %rbx
    addq    %rbx, %r11
    movsd   (%r11), %xmm0
    # &D[k*nl+j]
    movq    %r13, %r11
    movq    24(%rsp), %rbx
    imulq   %rbx, %r11
    addq    %r14, %r11
    salq    $3, %r11
    movq    80(%rsp), %rbx
    addq    %rbx, %r11
    movsd   (%r11), %xmm1
    mulsd   %xmm1, %xmm0
    # add to F
    movsd   (%r12), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r12)
    incq    %r13
    jmp     .L2k
    .L2jend:
    incq    %r14
    jmp     .L2j
    .L2iend:
    incq    %r15
    jmp     .L2i
    .L2end:

    # ===== Step 3: G = E*F =====
    xorq    %r15, %r15
    .L3i:
    cmpq    0(%rsp), %r15
    jge     .L3end
    xorq    %r14, %r14
    .L3j:
    cmpq    24(%rsp), %r14
    jge     .L3iend
    # &G[i*nl+j]
    movq    %r15, %r12
    movq    24(%rsp), %r13
    imulq   %r13, %r12
    addq    %r14, %r12
    salq    $3, %r12
    movq    88(%rsp), %r13
    addq    %r13, %r12
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r12)
    # inner loop
    xorq    %r13, %r13
    .L3k:
    cmpq    8(%rsp), %r13
    jge     .L3jend
    # &E[i*nj+k]
    movq    %r15, %r11
    movq    8(%rsp), %rbx
    imulq   %rbx, %r11
    addq    %r13, %r11
    salq    $3, %r11
    movq    40(%rsp), %rbx
    addq    %rbx, %r11
    movsd   (%r11), %xmm0
    # &F[k*nl+j]
    movq    %r13, %r11
    movq    24(%rsp), %rbx
    imulq   %rbx, %r11
    addq    %r14, %r11
    salq    $3, %r11
    movq    64(%rsp), %rbx
    addq    %rbx, %r11
    movsd   (%r11), %xmm1
    mulsd   %xmm1, %xmm0
    # add to G
    movsd   (%r12), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r12)
    incq    %r13
    jmp     .L3k
    .L3jend:
    incq    %r14
    jmp     .L3j
    .L3iend:
    incq    %r15
    jmp     .L3i
    .L3end:

    addq    $16, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

.size mm3, .-mm3
