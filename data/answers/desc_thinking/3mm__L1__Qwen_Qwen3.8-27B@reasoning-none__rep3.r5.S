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

    # Save sizes
    mov %rdi, %r12      # r12 = ni
    mov %rsi, %r13      # r13 = nj
    mov %rdx, %r14      # r14 = nk
    mov %rcx, %r15      # r15 = nl
    mov %r8,  %rbx      # rbx = nm

    # Save pointers
    mov %r9,  %r10      # r10 = E
    mov 80(%rsp), %r11  # r11 = A (at orig_rsp + 0)
    mov 88(%rsp), %r9   # r9 = B (at orig_rsp + 8)
    mov 96(%rsp), %r8   # r8 = F (at orig_rsp + 16)
    mov 104(%rsp), (%rsp)   # C -> [rsp+0]
    mov 112(%rsp), 8(%rsp)  # D -> [rsp+8]
    mov 120(%rsp), 16(%rsp) # G -> [rsp+16]

    # Phase 1: E = A * B
    # A: ni x nk (r11), B: nk x nj (r9), E: ni x nj (r10)
    # r12=ni, r13=nj, r14=nk
    xor %rcx, %rcx      # i = 0
.p1_i:
    cmp %r12, %rcx
    jge .p1_done
    xor %rax, %rax      # j = 0
.p1_j:
    cmp %r13, %rax
    jge .p1_jdone
    xorps %xmm1, %xmm1
    xor %rdx, %rdx      # k = 0
.p1_k:
    cmp %r14, %rdx
    jge .p1_kdone
    # A[i][k] = A[i*nk + k]
    mov %rcx, %r15
    imul %r14, %r15
    add %rdx, %r15
    movsd (%r11, %r15, 8), %xmm2
    # B[k][j] = B[k*nj + j]
    mov %rdx, %r15
    imul %r13, %r15
    add %rax, %r15
    movsd (%r9, %r15, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rdx
    jmp .p1_k
.p1_kdone:
    # E[i][j] = E[i*nj + j]
    mov %rcx, %r15
    imul %r13, %r15
    add %rax, %r15
    movsd %xmm1, (%r10, %r15, 8)
    inc %rax
    jmp .p1_j
.p1_jdone:
    inc %rcx
    jmp .p1_i
.p1_done:

    # Phase 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # Load C and D pointers into r11 and r9 (A and B no longer needed)
    mov (%rsp), %r11    # r11 = C
    mov 8(%rsp), %r9    # r9 = D
    # F is in r8, r13=nj, rbx=nm, r15=nl
    xor %rcx, %rcx      # i = 0
.p2_i:
    cmp %r13, %rcx
    jge .p2_done
    xor %rax, %rax      # j = 0
.p2_j:
    cmp %r15, %rax
    jge .p2_jdone
    xorps %xmm1, %xmm1
    xor %rdx, %rdx      # k = 0
.p2_k:
    cmp %rbx, %rdx
    jge .p2_kdone
    # C[i][k] = C[i*nm + k]
    mov %rcx, %r14
    imul %rbx, %r14
    add %rdx, %r14
    movsd (%r11, %r14, 8), %xmm2
    # D[k][j] = D[k*nl + j]
    mov %rdx, %r14
    imul %r15, %r14
    add %rax, %r14
    movsd (%r9, %r14, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rdx
    jmp .p2_k
.p2_kdone:
    # F[i][j] = F[i*nl + j]
    mov %rcx, %r14
    imul %r15, %r14
    add %rax, %r14
    movsd %xmm1, (%r8, %r14, 8)
    inc %rax
    jmp .p2_j
.p2_jdone:
    inc %rcx
    jmp .p2_i
.p2_done:

    # Phase 3: G = E * F
    # E: ni x nj (r10), F: nj x nl (r8), G: ni x nl (16(%rsp))
    # r12=ni, r13=nj, r15=nl
    mov 16(%rsp), %rsi  # rsi = G
    xor %rcx, %rcx      # i = 0
.p3_i:
    cmp %r12, %rcx
    jge .p3_done
    xor %rax, %rax      # j = 0
.p3_j:
    cmp %r15, %rax
    jge .p3_jdone
    xorps %xmm1, %xmm1
    xor %rdx, %rdx      # k = 0
.p3_k:
    cmp %r13, %rdx
    jge .p3_kdone
    # E[i][k] = E[i*nj + k]
    mov %rcx, %r14
    imul %r13, %r14
    add %rdx, %r14
    movsd (%r10, %r14, 8), %xmm2
    # F[k][j] = F[k*nl + j]
    mov %rdx, %r14
    imul %r15, %r14
    add %rax, %r14
    movsd (%r8, %r14, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rdx
    jmp .p3_k
.p3_kdone:
    # G[i][j] = G[i*nl + j]
    mov %rcx, %r14
    imul %r15, %r14
    add %rax, %r14
    movsd %xmm1, (%rsi, %r14, 8)
    inc %rax
    jmp .p3_j
.p3_jdone:
    inc %rcx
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
