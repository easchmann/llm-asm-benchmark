    .file   "mm2.s"
    .text
    .globl  mm2
    .p2align 4
    .type   mm2, @function
    .size   mm2, .-mm2

mm2:
    # System V x86-64 calling convention:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # %xmm0 = alpha, %xmm1 = beta
    # %rsp+8  = tmp
    # %rsp+16 = A
    # %rsp+24 = B
    # %rsp+32 = C
    # %rsp+40 = D

    # Prologue: push callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # Save sizes into callee-saved registers
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl

    # Save pointers from stack
    # After 6 pushes (48 bytes), original args are at:
    # rsp + 48 + 8 = 56 -> tmp
    # rsp + 48 + 16 = 64 -> A
    # rsp + 48 + 24 = 72 -> B
    # rsp + 48 + 32 = 80 -> C
    # rsp + 48 + 40 = 88 -> D
    movq    56(%rsp), %rbx  # tmp
    movq    64(%rsp), %r10  # A
    movq    72(%rsp), %r11  # B
    movq    80(%rsp), %r14  # Wait, r14 is nk. Let me use different regs.

    # Let me reassign:
    # %r12 = ni
    # %r13 = nj
    # %r14 = nk
    # %r15 = nl
    # %rbx = tmp
    # %r10 = A
    # %r11 = B
    # We need regs for C and D. Let's use %r9 and %r8? No, they're volatile but fine.
    # Or better, let's load C and D into registers we haven't used yet.
    # We have %rax, %rcx, %rdx, %rsi, %rdi available (volatile)
    # But we need them for loop counters. Let's use scratch carefully.

    # Let me restart register assignment more carefully:
    # Callee-saved: %rbx, %r12, %r13, %r14, %r15, %r10, %r11
    # %r12 = ni
    # %r13 = nj
    # %r14 = nk
    # %r15 = nl
    # %rbx = tmp
    # %r10 = A
    # %r11 = B
    # For C and D, I'll load them into volatile regs when needed, or use scratch.

    # Actually, let's just use a simpler approach with local variables on stack if needed.
    # But let's try to keep pointers in registers.

    # Reload pointers:
    movq    56(%rsp), %rbx  # tmp
    movq    64(%rsp), %r10  # A
    movq    72(%rsp), %r11  # B
    # C and D: I'll load them as needed or store in other regs
    # Let's use %r9 for C and %r8 for D (volatile, but we control their lifetime)

    movq    80(%rsp), %r9   # C
    movq    88(%rsp), %r8   # D

    # Now:
    # r12=ni, r13=nj, r14=nk, r15=nl
    # rbx=tmp, r10=A, r11=B, r9=C, r8=D
    # xmm0=alpha, xmm1=beta

    # ============================================
    # Phase 1: tmp = alpha * (A * B)
    # for i in 0..ni-1:
    #   for j in 0..nj-1:
    #     sum = 0
    #     for k in 0..nk-1:
    #       sum += A[i][k] * B[k][j]
    #     tmp[i][j] = alpha * sum
    # ============================================

    xorl    %ecx, %ecx      # i = 0

.p1_i_loop:
    cmpq    %r12, %rcx
    jge     .p1_done

    # A row i base: A + i * nk * 8
    # We'll compute this as we go

    xorl    %esi, %esi      # j = 0

.p1_j_loop:
    cmpq    %r13, %rsi
    jge     .p1_next_i

    # sum = 0
    xorpd   %xmm2, %xmm2

    xorl    %edx, %edx      # k = 0

.p1_k_loop:
    cmpq    %r14, %rdx
    jge     .p1_k_done

    # A[i][k]: address = A + (i * nk + k) * 8
    # = A + i * nk * 8 + k * 8
    # Let's compute: linear_idx_A = i * nk + k
    movq    %rcx, %rax
    imulq   %r14, %rax      # rax = i * nk
    addq    %rdx, %rax      # rax = i * nk + k
    leaq    (%r10, %rax, 8), %rax  # rax = A + (i*nk+k)*8
    movsd   (%rax), %xmm3

    # B[k][j]: address = B + (k * nj + j) * 8
    # = B + k * nj * 8 + j * 8
    movq    %rdx, %rax
    imulq   %r13, %rax      # rax = k * nj
    addq    %rsi, %rax      # rax = k * nj + j
    leaq    (%r11, %rax, 8), %rax  # rax = B + (k*nj+j)*8
    movsd   (%rax), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rdx
    jmp     .p1_k_loop

.p1_k_done:
    # tmp[i][j] = alpha * sum
    # address = tmp + (i * nj + j) * 8
    movq    %rcx, %rax
    imulq   %r13, %rax      # rax = i * nj
    addq    %rsi, %rax      # rax = i * nj + j
    leaq    (%rbx, %rax, 8), %rax  # rax = tmp + (i*nj+j)*8

    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rax)

    incq    %rsi
    jmp     .p1_j_loop

.p1_next_i:
    incq    %rcx
    jmp     .p1_i_loop

.p1_done:
    # ============================================
    # Phase 2: D = beta * D + (tmp * C)
    # for i in 0..ni-1:
    #   for j in 0..nl-1:
    #     sum = 0
    #     for k in 0..nj-1:
    #       sum += tmp[i][k] * C[k][j]
    #     D[i][j] = beta * D[i][j] + sum
    # ============================================

    xorl    %ecx, %ecx      # i = 0

.p2_i_loop:
    cmpq    %r12, %rcx
    jge     .p2_done

    xorl    %esi, %esi      # j = 0 (over nl)

.p2_j_loop:
    cmpq    %r15, %rsi
    jge     .p2_next_i

    # sum = 0
    xorpd   %xmm2, %xmm2

    xorl    %edx, %edx      # k = 0 (over nj)

.p2_k_loop:
    cmpq    %r13, %rdx
    jge     .p2_k_done

    # tmp[i][k]: address = tmp + (i * nj + k) * 8
    movq    %rcx, %rax
    imulq   %r13, %rax      # rax = i * nj
    addq    %rdx, %rax      # rax = i * nj + k
    leaq    (%rbx, %rax, 8), %rax  # rax = tmp + (i*nj+k)*8
    movsd   (%rax), %xmm3

    # C[k][j]: address = C + (k * nl + j) * 8
    movq    %rdx, %rax
    imulq   %r15, %rax      # rax = k * nl
    addq    %rsi, %rax      # rax = k * nl + j
    leaq    (%r9, %rax, 8), %rax   # rax = C + (k*nl+j)*8
    movsd   (%rax), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rdx
    jmp     .p2_k_loop

.p2_k_done:
    # D[i][j] = beta * D[i][j] + sum
    # address = D + (i * nl + j) * 8
    movq    %rcx, %rax
    imulq   %r15, %rax      # rax = i * nl
    addq    %rsi, %rax      # rax = i * nl + j
    leaq    (%r8, %rax, 8), %rax   # rax = D + (i*nl+j)*8

    movsd   (%rax), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rax)

    incq    %rsi
    jmp     .p2_j_loop

.p2_next_i:
    incq    %rcx
    jmp     .p2_i_loop

.p2_done:
    # Epilogue
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .note.GNU-stack,"",@progbits
