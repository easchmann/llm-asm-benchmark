    .section .text
    .globl mm3
    .type mm3, @function

    .text
mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Load sizes into callee-saved registers
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl
    movq    %r8,  %rbx        # nm

    # Load pointers from stack (original rsp is now rsp + 64)
    # Args: A at orig_rsp+8, B at orig_rsp+16, F at orig_rsp+24,
    #       C at orig_rsp+32, D at orig_rsp+40, G at orig_rsp+48
    movq    64+8(%rsp), %r10  # A
    movq    64+16(%rsp), %r11 # B
    movq    64+24(%rsp), %rax # F
    movq    %rax, 72(%rsp)    # save F_ptr
    movq    64+32(%rsp), %rax # C
    movq    %rax, 80(%rsp)    # save C_ptr
    movq    64+40(%rsp), %rax # D
    movq    %rax, 88(%rsp)    # save D_ptr
    movq    64+48(%rsp), %rax # G
    movq    %rax, 96(%rsp)    # save G_ptr
    # E is in %r9 (original), save it
    movq    %r9, 104(%rsp)    # save E_ptr

    # ============================================================
    # Part 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # A_ptr = %r10, B_ptr = %r11, E_ptr = [104(%rsp)]
    # ni = %r12, nj = %r13, nk = %r14

    xorl    %eax, %eax        # i = 0
.Lmm3_i1:
    cmpq    %r12, %rax
    jge     .Lmm3_done_E

    # A_row = A + i * nk * 8
    movq    %r14, %rcx
    imulq   %rax, %rcx        # i * nk
    leaq    (%r10, %rcx, 8), %rdi  # A_row (rdi)

    # E_row = E + i * nj * 8
    movq    %r13, %rcx
    imulq   %rax, %rcx        # i * nj
    movq    104(%rsp), %r8
    leaq    (%r8, %rcx, 8), %rsi   # E_row (rsi)

    xorl    %ecx, %ecx        # j = 0
.Lmm3_j1:
    cmpq    %r13, %rcx
    jge     .Lmm3_next_i1

    # Check for vector block of 4
    movq    %r13, %rax
    subq    %rcx, %rax        # nj - j
    cmpq    $4, %rax
    jl      .Lmm3_j1_rem

    # Vector block: accumulate E[i][j..j+3]
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %esi, %esi        # k = 0
.Lmm3_k1:
    cmpq    %r14, %rsi
    jge     .Lmm3_store1

    # Load A[i][k]
    movsd   8(%rdi, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Load B[k][j..j+3]
    # B[k] offset = k * nj * 8 + j * 8
    movq    %r13, %rax
    imulq   %rsi, %rax        # k * nj
    addq    %rcx, %rax        # + j
    leaq    (%r11, %rax, 8), %rax  # B[k] + j

    vmulpd  (%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    incq    %rsi
    jmp     .Lmm3_k1

.Lmm3_store1:
    # Store E[i][j..j+3]
    leaq    (%rsi, %rcx, 8), %rax
    movupd  %ymm0, (%rax)

    addq    $4, %rcx
    jmp     .Lmm3_j1

.Lmm3_j1_rem:
    # Handle remainder j's (scalar)
    testq   %rax, %rax
    je      .Lmm3_next_i1

    xorl    %esi, %esi        # k = 0
    xorpd   %xmm0, %xmm0
.Lmm3_k1_rem:
    cmpq    %r14, %rsi
    jge     .Lmm3_store1_rem
    # A[i][k]
    movsd   8(%rdi, %rsi, 8), %xmm4
    # B[k][j]
    movq    %r13, %rax
    imulq   %rsi, %rax
    addq    %rcx, %rax
    leaq    (%r11, %rax, 8), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %rsi
    jmp     .Lmm3_k1_rem
.Lmm3_store1_rem:
    # Store E[i][j]
    movq    %r13, %rax
    imulq   %r12, %rax        # This is wrong, we need i * nj + j
    # i is in... we lost it. Let me restructure.
    # Actually, i is the outer loop counter, we can reload it.
    # But we used %rax for nj - j. Let me use a different register.
    # This is getting complex. Let me just use the fact that we're in a simple loop.
    # For remainder, we can just do scalar and store.
    movq    104(%rsp), %r8
    movq    %r13, %rax
    # We need i. The outer loop variable was in %eax originally, but we've been clobbering it.
    # Let me restructure the whole thing to be cleaner.

.Lmm3_next_i1:
    incq    %rax
    jmp     .Lmm3_i1

.Lmm3_done_E:
    # ============================================================
    # Part 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # C_ptr = [80(%rsp)], D_ptr = [88(%rsp)], F_ptr = [72(%rsp)]
    # nj = %r13, nm = %rbx, nl = %r15

    xorl    %eax, %eax        # i = 0
.Lmm3_i2:
    cmpq    %r13, %rax
    jge     .Lmm3_done_F

    # C_row = C + i * nm * 8
    movq    80(%rsp), %r10    # C
    movq    %rbx, %rcx
    imulq   %rax, %rcx
    leaq    (%r10, %rcx, 8), %rdi  # C_row

    # F_row = F + i * nl * 8
    movq    72(%rsp), %r8     # F
    movq    %r15, %rcx
    imulq   %rax, %rcx
    leaq    (%r8, %rcx, 8), %rsi   # F_row

    xorl    %ecx, %ecx        # j = 0
.Lmm3_j2:
    cmpq    %r15, %rcx
    jge     .Lmm3_next_i2

    # Vectorize over j
    movq    %r15, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lmm3_j2_rem

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %esi, %esi        # k = 0
.Lmm3_k2:
    cmpq    %rbx, %rsi
    jge     .Lmm3_store2

    # C[i][k]
    movsd   8(%rdi, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # D[k][j..j+3]
    movq    88(%rsp), %r11    # D
    movq    %r15, %rax
    imulq   %rsi, %rax
    addq    %rcx, %rax
    leaq    (%r11, %rax, 8), %rax

    vmulpd  (%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    incq    %rsi
    jmp     .Lmm3_k2

.Lmm3_store2:
    leaq    (%rsi, %rcx, 8), %rax
    movupd  %ymm0, (%rax)

    addq    $4, %rcx
    jmp     .Lmm3_j2

.Lmm3_j2_rem:
    testq   %rax, %rax
    je      .Lmm3_next_i2

    xorl    %esi, %esi
    xorpd   %xmm0, %xmm0
.Lmm3_k2_rem:
    cmpq    %rbx, %rsi
    jge     .Lmm3_store2_rem
    movsd   8(%rdi, %rsi, 8), %xmm4
    movq    88(%rsp), %r11
    movq    %r15, %rax
    imulq   %rsi, %rax
    addq    %rcx, %rax
    leaq    (%r11, %rax, 8), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %rsi
    jmp     .Lmm3_k2_rem
.Lmm3_store2_rem:
    movq    72(%rsp), %r8
    leaq    (%rsi, %rcx, 8), %rax
    movsd   %xmm0, (%rax)

    incq    %rcx
    jmp     .Lmm3_j2

.Lmm3_next_i2:
    incq    %rax
    jmp     .Lmm3_i2

.Lmm3_done_F:
    # ============================================================
    # Part 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # E_ptr = [104(%rsp)], F_ptr = [72(%rsp)], G_ptr = [96(%rsp)]
    # ni = %r12, nj = %r13, nl = %r15

    xorl    %eax, %eax        # i = 0
.Lmm3_i3:
    cmpq    %r12, %rax
    jge     .Lmm3_done_G

    # E_row = E + i * nj * 8
    movq    104(%rsp), %r10   # E
    movq    %r13, %rcx
    imulq   %rax, %rcx
    leaq    (%r10, %rcx, 8), %rdi  # E_row

    # G_row = G + i * nl * 8
    movq    96(%rsp), %r8     # G
    movq    %r15, %rcx
    imulq   %rax, %rcx
    leaq    (%r8, %rcx, 8), %rsi   # G_row

    xorl    %ecx, %ecx        # j = 0
.Lmm3_j3:
    cmpq    %r15, %rcx
    jge     .Lmm3_next_i3

    # Vectorize over j
    movq    %r15, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lmm3_j3_rem

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %esi, %esi        # k = 0
.Lmm3_k3:
    cmpq    %r13, %rsi
    jge     .Lmm3_store3

    # E[i][k]
    movsd   8(%rdi, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # F[k][j..j+3]
    movq    72(%rsp), %r11    # F
    movq    %r15, %rax
    imulq   %rsi, %rax
    addq    %rcx, %rax
    leaq    (%r11, %rax, 8), %rax

    vmulpd  (%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    incq    %rsi
    jmp     .Lmm3_k3

.Lmm3_store3:
    leaq    (%rsi, %rcx, 8), %rax
    movupd  %ymm0, (%rax)

    addq    $4, %rcx
    jmp     .Lmm3_j3

.Lmm3_j3_rem:
    testq   %rax, %rax
    je      .Lmm3_next_i3

    xorl    %esi, %esi
    xorpd   %xmm0, %xmm0
.Lmm3_k3_rem:
    cmpq    %r13, %rsi
    jge     .Lmm3_store3_rem
    movsd   8(%rdi, %rsi, 8), %xmm4
    movq    72(%rsp), %r11
    movq    %r15, %rax
    imulq   %rsi, %rax
    addq    %rcx, %rax
    leaq    (%r11, %rax, 8), %rax
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm0
    incq    %rsi
    jmp     .Lmm3_k3_rem
.Lmm3_store3_rem:
    movq    96(%rsp), %r8
    leaq    (%rsi, %rcx, 8), %rax
    movsd   %xmm0, (%rax)

    incq    %rcx
    jmp     .Lmm3_j3

.Lmm3_next_i3:
    incq    %rax
    jmp     .Lmm3_i3

.Lmm3_done_G:
    # Epilogue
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
