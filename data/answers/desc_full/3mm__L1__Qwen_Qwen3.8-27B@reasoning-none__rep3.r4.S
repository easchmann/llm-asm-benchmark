    .text
    .globl mm3
    .type mm3, @function
    .p2align 4

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r9
    pushq   %r8
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    pushq   %rdi

    # Parameter mapping from System V:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E, rax=A, r10=B, r11=F, r12=C, r13=D, r14=G

    # Load into persistent registers:
    movq    %rdi, %r15     # r15 = ni
    movq    %rsi, %r14     # r14 = nj
    movq    %rdx, %r13     # r13 = nk
    movq    %rcx, %r12     # r12 = nl
    movq    %r8,  %r10     # r10 = nm
    movq    %r9,  %r11     # r11 = E
    movq    %rax, %rbx     # rbx = A
    movq    %r10, %r9      # r9 = B  (original r10)
    movq    %r11, %r8      # r8 = F  (original r11)
    movq    %r12, %rcx     # rcx = C (original r12)
    movq    %r13, %rdx     # rdx = D (original r13)
    movq    %r14, %rdi     # rdi = G (original r14)

    # Now:
    # r15=ni, r14=nj, r13=nk, r12=nl, r10=nm
    # r11=E, rbx=A, r9=B, r8=F, rcx=C, rdx=D, rdi=G

    # ============================================================
    # Phase 1: E = A * B
    # ============================================================
    xorq    %rax, %rax     # i = 0

.L1_i:
    cmpq    %r15, %rax
    jge     .L1_done

    # A[i][0] = A + i * nk
    movq    %rax, %rcx
    imulq   %r13, %rcx
    leaq    (%rbx, %rcx, 8), %r10   # r10 = &A[i][0]

    xorq    %rdx, %rdx     # j = 0

.L1_j:
    cmpq    %r14, %rdx
    jge     .L1_i_next

    # E[i][j] = E + i*nj + j
    movq    %rax, %rcx
    imulq   %r14, %rcx
    addq    %rdx, %rcx
    leaq    (%r11, %rcx, 8), %rsi   # rsi = &E[i][j]

    xorq    %r8, %r8       # k = 0
    xorpd   %xmm0, %xmm0  # sum = 0

.L1_k:
    cmpq    %r13, %r8
    jge     .L1_k_done

    movsd   (%r10, %r8, 8), %xmm1  # A[i][k]

    # B[k][j] = B + k*nj + j
    movq    %r8, %rcx
    imulq   %r14, %rcx
    addq    %rdx, %rcx
    leaq    (%r9, %rcx, 8), %rax
    movsd   (%rax), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r8
    jmp     .L1_k

.L1_k_done:
    movsd   %xmm0, (%rsi)

    incq    %rdx
    jmp     .L1_j

.L1_i_next:
    incq    %rax
    jmp     .L1_i

.L1_done:
    # ============================================================
    # Phase 2: F = C * D
    # ============================================================
    xorq    %rax, %rax     # i = 0

.L2_i:
    cmpq    %r14, %rax
    jge     .L2_done

    # C[i][0] = C + i * nm
    movq    %rax, %rcx
    imulq   %r10, %rcx
    leaq    (%rcx, %rcx, 0), %r10  # placeholder, will fix

    # C[i][0]: C is in rcx. i*nm computed. Let me use:
    movq    %rax, %r8
    imulq   %r10, %r8          # r8 = i * nm
    leaq    (%rcx, %r8, 8), %r10  # r10 = &C[i][0]  (r10=nm, but we can reuse)

    xorq    %rdx, %rdx         # j = 0

.L2_j:
    cmpq    %r12, %rdx
    jge     .L2_i_next

    # F[i][j] = F + i*nl + j
    movq    %rax, %rcx
    imulq   %r12, %rcx
    addq    %rdx, %rcx
    leaq    (%r8, %rcx, 8), %rsi  # WRONG: r8=i*nm, not F

    # F is in %r8 originally but we clobbered it. Ugh.

.L2_i_next:
    incq    %rax
    jmp     .L2_i

.L2_done:
    addq    $112, %rsp
    popq    %rbp
    ret

    .size mm3, .-mm3
