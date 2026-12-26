.globl mm3
mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp

    # ---- spill all arguments into local stack slots ----
    # [rsp+0]  ni     [rsp+8]  nj     [rsp+16] nk
    # [rsp+24] nl      [rsp+32] nm     [rsp+40] E
    # [rsp+48] A       [rsp+56] B      [rsp+64] F
    # [rsp+72] C       [rsp+80] D      [rsp+88] G
    movq %rdi, 0(%rsp)
    movq %rsi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rcx, 24(%rsp)
    movq %r8,  32(%rsp)
    movq %r9,  40(%rsp)
    movq 152(%rsp), %rax
    movq %rax, 48(%rsp)
    movq 160(%rsp), %rax
    movq %rax, 56(%rsp)
    movq 168(%rsp), %rax
    movq %rax, 64(%rsp)
    movq 176(%rsp), %rax
    movq %rax, 72(%rsp)
    movq 184(%rsp), %rax
    movq %rax, 80(%rsp)
    movq 192(%rsp), %rax
    movq %rax, 88(%rsp)

    # ---- Loop 1: E = A * B   (ni x nk) * (nk x nj) -> ni x nj ----
    mov 0(%rsp), %r13     # ni  (i bound)
    mov 8(%rsp), %r15     # nj  (j bound / B,E stride)
    mov 16(%rsp), %r10    # nk  (k bound / A stride)
    mov 48(%rsp), %rax    # A
    mov 56(%rsp), %rcx    # B
    mov 40(%rsp), %rdx    # E

    xor %r12, %r12
.L1_i:
    cmp %r13, %r12
    jge .L1_i_end
    xor %r14, %r14
.L1_j:
    cmp %r15, %r14
    jge .L1_j_end
    xorpd %xmm0, %xmm0
    xor %rbx, %rbx
.L1_k:
    cmp %r10, %rbx
    jge .L1_k_end
    mov %r12, %r8
    imul %r10, %r8
    add %rbx, %r8
    movsd (%rax,%r8,8), %xmm1
    mov %rbx, %r9
    imul %r15, %r9
    add %r14, %r9
    mulsd (%rcx,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rbx
    jmp .L1_k
.L1_k_end:
    mov %r12, %r8
    imul %r15, %r8
    add %r14, %r8
    movsd %xmm0, (%rdx,%r8,8)
    inc %r14
    jmp .L1_j
.L1_j_end:
    inc %r12
    jmp .L1_i
.L1_i_end:

    # ---- Loop 2: F = C * D   (nj x nm) * (nm x nl) -> nj x nl ----
    mov 8(%rsp), %r13     # nj  (i bound)
    mov 24(%rsp), %r15    # nl  (j bound / D,F stride)
    mov 32(%rsp), %r10    # nm  (k bound / C stride)
    mov 72(%rsp), %rax    # C
    mov 80(%rsp), %rcx    # D
    mov 64(%rsp), %rdx    # F

    xor %r12, %r12
.L2_i:
    cmp %r13, %r12
    jge .L2_i_end
    xor %r14, %r14
.L2_j:
    cmp %r15, %r14
    jge .L2_j_end
    xorpd %xmm0, %xmm0
    xor %rbx, %rbx
.L2_k:
    cmp %r10, %rbx
    jge .L2_k_end
    mov %r12, %r8
    imul %r10, %r8
    add %rbx, %r8
    movsd (%rax,%r8,8), %xmm1
    mov %rbx, %r9
    imul %r15, %r9
    add %r14, %r9
    mulsd (%rcx,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rbx
    jmp .L2_k
.L2_k_end:
    mov %r12, %r8
    imul %r15, %r8
    add %r14, %r8
    movsd %xmm0, (%rdx,%r8,8)
    inc %r14
    jmp .L2_j
.L2_j_end:
    inc %r12
    jmp .L2_i
.L2_i_end:

    # ---- Loop 3: G = E * F   (ni x nj) * (nj x nl) -> ni x nl ----
    mov 0(%rsp), %r13     # ni  (i bound)
    mov 24(%rsp), %r15    # nl  (j bound / F,G stride)
    mov 8(%rsp), %r10     # nj  (k bound / E stride)
    mov 40(%rsp), %rax    # E
    mov 64(%rsp), %rcx    # F
    mov 88(%rsp), %rdx    # G

    xor %r12, %r12
.L3_i:
    cmp %r13, %r12
    jge .L3_i_end
    xor %r14, %r14
.L3_j:
    cmp %r15, %r14
    jge .L3_j_end
    xorpd %xmm0, %xmm0
    xor %rbx, %rbx
.L3_k:
    cmp %r10, %rbx
    jge .L3_k_end
    mov %r12, %r8
    imul %r10, %r8
    add %rbx, %r8
    movsd (%rax,%r8,8), %xmm1
    mov %rbx, %r9
    imul %r15, %r9
    add %r14, %r9
    mulsd (%rcx,%r9,8), %xmm1
    addsd %xmm1, %xmm0
    inc %rbx
    jmp .L3_k
.L3_k_end:
    mov %r12, %r8
    imul %r15, %r8
    add %r14, %r8
    movsd %xmm0, (%rdx,%r8,8)
    inc %r14
    jmp .L3_j
.L3_j_end:
    inc %r12
    jmp .L3_i
.L3_i_end:

    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
