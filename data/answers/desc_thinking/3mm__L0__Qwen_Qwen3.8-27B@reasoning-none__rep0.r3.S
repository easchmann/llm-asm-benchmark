.section .text
.globl mm3
.type mm3, @function

mm3:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    subq    $8, %rsp

    # Stack layout from (%rsp) after the 6 pushes and subq $8:
    # We need to store all 12 arguments.
    # Arguments in registers:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Arguments on stack (relative to current rsp, before our stores):
    # The original stack (before pushes) had:
    # original_rsp+0: return address (but we are in callee, so the caller's stack)
    # Actually, the 7th-12th args are on the stack at:
    # original_rsp+0: B (7th arg)
    # original_rsp+8: F (8th arg)
    # original_rsp+16: C (9th arg)
    # original_rsp+24: D (10th arg)
    # original_rsp+32: G (11th arg)
    # Wait, the function has 11 params: ni, nj, nk, nl, nm, E, A, B, F, C, D, G -> 12 params.
    # System V AMD64 ABI:
    # 1: rdi (ni)
    # 2: rsi (nj)
    # 3: rdx (nk)
    # 4: rcx (nl)
    # 5: r8  (nm)
    # 6: r9  (E)
    # 7: [rsp+0]  (A)
    # 8: [rsp+8]  (B)
    # 9: [rsp+16] (F)
    # 10:[rsp+24] (C)
    # 11:[rsp+32] (D)
    # 12:[rsp+40] (G)
    
    # After 6 pushes (48 bytes) and subq $8, current rsp = original_rsp - 56.
    # So original_rsp = current_rsp + 56.
    # A is at original_rsp + 0 = current_rsp + 56
    # B is at original_rsp + 8 = current_rsp + 64
    # F is at original_rsp + 16 = current_rsp + 72
    # C is at original_rsp + 24 = current_rsp + 80
    # D is at original_rsp + 32 = current_rsp + 88
    # G is at original_rsp + 40 = current_rsp + 96

    # Let's use a local stack area for all parameters.
    # We'll store them starting at %rsp.
    # But %rsp is already 56 bytes below original.
    # Let's just use specific offsets from current %rsp.
    
    # Save to local stack variables.
    # We'll allocate space for them.
    # Current %rsp has 8 bytes of padding from subq $8.
    # Let's just store everything at convenient offsets.
    
    # ni -> (%rsp)
    # nj -> 8(%rsp)
    # nk -> 16(%rsp)
    # nl -> 24(%rsp)
    # nm -> 32(%rsp)
    # E  -> 40(%rsp)
    # A  -> 48(%rsp)
    # B  -> 56(%rsp)
    # F  -> 64(%rsp)
    # C  -> 72(%rsp)
    # D  -> 80(%rsp)
    # G  -> 88(%rsp)
    
    movq    %rdi, (%rsp)      # ni
    movq    %rsi, 8(%rsp)     # nj
    movq    %rdx, 16(%rsp)    # nk
    movq    %rcx, 24(%rsp)    # nl
    movq    %r8,  32(%rsp)    # nm
    movq    %r9,  40(%rsp)    # E
    
    # Load A, B, F, C, D, G from original stack
    movq    56(%rsp), 48(%rsp)  # A
    movq    64(%rsp), 56(%rsp)  # B
    movq    72(%rsp), 64(%rsp)  # F
    movq    80(%rsp), 72(%rsp)  # C
    movq    88(%rsp), 80(%rsp)  # D
    movq    96(%rsp), 88(%rsp)  # G

    # ===== Step 1: E = A*B =====
    xorq    %r15, %r15
    .L1i:
    movq    (%rsp), %r11
    cmpq    %r11, %r15
    jge     .L1end
    xorq    %r14, %r14
    .L1j:
    movq    8(%rsp), %r11
    cmpq    %r11, %r14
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
    movq    16(%rsp), %r11
    cmpq    %r11, %r13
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
    movq    8(%rsp), %r11
    cmpq    %r11, %r15
    jge     .L2end
    xorq    %r14, %r14
    .L2j:
    movq    24(%rsp), %r11
    cmpq    %r11, %r14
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
    movq    32(%rsp), %r11
    cmpq    %r11, %r13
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
    movq    (%rsp), %r11
    cmpq    %r11, %r15
    jge     .L3end
    xorq    %r14, %r14
    .L3j:
    movq    24(%rsp), %r11
    cmpq    %r11, %r14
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
    movq    8(%rsp), %r11
    cmpq    %r11, %r13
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

    addq    $8, %rsp
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

.size mm3, .-mm3
