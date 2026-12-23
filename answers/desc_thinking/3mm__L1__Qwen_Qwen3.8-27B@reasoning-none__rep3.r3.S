    .text
    .globl mm3
    .type mm3, @function

mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11
    sub $32, %rsp

    # At entry, per System V:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl, %r8 = nm, %r9 = E
    # Stack args (original rsp based):
    #   +8 = A, +16 = B, +24 = F, +32 = C, +40 = D, +48 = G
    # After 8 pushes + 32 sub, original rsp is at 64(%rsp)
    # So A at 72(%rsp), B at 80(%rsp), F at 88(%rsp), C at 96(%rsp), D at 104(%rsp), G at 112(%rsp)

    mov %rdi, %r12           # ni
    mov %rsi, %r13           # nj
    mov %rdx, %r14           # nk
    mov %rcx, %r15           # nl
    mov %r8,  %rbx           # nm
    mov %r9,  %r10           # E

    mov 72(%rsp), %r11       # A
    mov 80(%rsp), %rax       # B
    mov 88(%rsp), %rcx       # F
    mov 96(%rsp), %r8        # C
    mov 104(%rsp), %r9       # D
    mov 112(%rsp), %rdi      # G

    # ====================
    # Phase 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # ====================
    xor %rsi, %rsi
.p1_i:
    cmp %r12, %rsi
    jge .p1_done
    xor %rdx, %rdx
.p1_j:
    cmp %r13, %rdx
    jge .p1_jdone
    xorps %xmm1, %xmm1
    xor %rax, %rax
.p1_k:
    cmp %r14, %rax
    jge .p1_kdone
    # idx_a = i * nk + k
    mov %rsi, %r15
    imul %r14, %r15
    add %rax, %r15
    movsd (%r11, %r15, 8), %xmm2
    # idx_b = k * nj + j
    mov %rax, %r15
    imul %r13, %r15
    add %rdx, %r15
    movsd (%rax, %r15, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rax
    jmp .p1_k
.p1_kdone:
    mov %rsi, %r15
    imul %r13, %r15
    add %rdx, %r15
    movsd %xmm1, (%r10, %r15, 8)
    inc %rdx
    jmp .p1_j
.p1_jdone:
    inc %rsi
    jmp .p1_i
.p1_done:

    # ====================
    # Phase 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # ====================
    xor %rsi, %rsi
.p2_i:
    cmp %r13, %rsi
    jge .p2_done
    xor %rdx, %rdx
.p2_j:
    cmp %r15, %rdx
    jge .p2_jdone
    xorps %xmm1, %xmm1
    xor %rax, %rax
.p2_k:
    cmp %rbx, %rax
    jge .p2_kdone
    # idx_c = i * nm + k
    mov %rsi, %r15
    imul %rbx, %r15
    add %rax, %r15
    movsd (%r8, %r15, 8), %xmm2
    # idx_d = k * nl + j
    mov %rax, %r15
    imul %r15, %r15
    add %rdx, %r15
    movsd (%r9, %r15, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rax
    jmp .p2_k
.p2_kdone:
    mov %rsi, %r15
    imul %r15, %r15
    add %rdx, %r15
    movsd %xmm1, (%rcx, %r15, 8)
    inc %rdx
    jmp .p2_j
.p2_jdone:
    inc %rsi
    jmp .p2_i
.p2_done:

    # ====================
    # Phase 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # ====================
    xor %rsi, %rsi
.p3_i:
    cmp %r12, %rsi
    jge .p3_done
    xor %rdx, %rdx
.p3_j:
    cmp %r15, %rdx
    jge .p3_jdone
    xorps %xmm1, %xmm1
    xor %rax, %rax
.p3_k:
    cmp %r13, %rax
    jge .p3_kdone
    # idx_e = i * nj + k
    mov %rsi, %r15
    imul %r13, %r15
    add %rax, %r15
    movsd (%r10, %r15, 8), %xmm2
    # idx_f = k * nl + j
    mov %rax, %r15
    imul %r15, %r15
    add %rdx, %r15
    movsd (%rcx, %r15, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rax
    jmp .p3_k
.p3_kdone:
    mov %rsi, %r15
    imul %r15, %r15
    add %rdx, %r15
    movsd %xmm1, (%rdi, %r15, 8)
    inc %rdx
    jmp .p3_j
.p3_jdone:
    inc %rsi
    jmp .p3_i
.p3_done:

    add $32, %rsp
    pop %r11
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size mm3, .-mm3
