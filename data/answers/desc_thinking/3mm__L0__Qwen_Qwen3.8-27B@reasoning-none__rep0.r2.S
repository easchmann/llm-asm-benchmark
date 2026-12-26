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

    # Save arguments to stack
    # Current %rsp points to saved r11
    # Let me use specific stack locations for all 12 values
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

    movq    %rdi, (%rsp)      # ni
    movq    %rsi, 8(%rsp)     # nj
    movq    %rdx, 16(%rsp)    # nk
    movq    %rcx, 24(%rsp)    # nl
    movq    %r8,  32(%rsp)    # nm
    movq    %r9,  40(%rsp)    # E
    movq    %r10, 48(%rsp)    # A

    # At entry, before any pushes, the original stack had:
    # original_rsp+8: B
    # original_rsp+16: F
    # original_rsp+24: C
    # original_rsp+32: D
    # original_rsp+40: G
    # We pushed 6 registers (48 bytes) and subq $8, so total 56 bytes
    # original_rsp = current_rsp + 56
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
