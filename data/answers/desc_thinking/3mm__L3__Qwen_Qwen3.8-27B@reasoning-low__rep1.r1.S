.text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rax
    subq $48, %rsp

    # Save register arguments to local frame
    movq %rdi, -8(%rbp)     # ni
    movq %rsi, -16(%rbp)    # nj
    movq %rdx, -24(%rbp)    # nk
    movq %rcx, -32(%rbp)    # nl
    movq %r8,  -40(%rbp)    # nm
    movq %r9,  -48(%rbp)    # E ptr

    # Stack arguments (return address is at 8(%rbp)):
    # 16(%rbp) = A  (7th)
    # 24(%rbp) = B  (8th)
    # 32(%rbp) = F  (9th)
    # 40(%rbp) = C  (10th)
    # 48(%rbp) = D  (11th)
    # 56(%rbp) = G  (12th)

    # ===== MUL1: E = A * B (ni x nk) * (nk x nj) = ni x nj =====
    movq -8(%rbp),  %r12    # ni
    movq -16(%rbp), %r13    # nj
    movq -24(%rbp), %r14    # nk
    movq 16(%rbp),  %r10    # A
    movq 24(%rbp),  %r11    # B
    movq -48(%rbp), %r8     # E

    xorq %rcx, %rcx
.Lm1_i:
    cmpq %r12, %rcx
    jge .Lm1_done
    movq %rcx, %rax
    imulq %r14, %rax
    leaq (%r10, %rax, 8), %rdi
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%r8, %rax, 8), %rsi
    xorq %rdx, %rdx
.Lm1_j:
    cmpq %r13, %rdx
    jge .Lm1_ni
    xorps %xmm0, %xmm0
    leaq (%r11, %rdx, 8), %rax
    movq %rdi, %rbx
    xorq %r9, %r9
.Lm1_k:
    cmpq %r14, %r9
    jge .Lm1_kd
    movsd (%rbx), %xmm1
    mulsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rbx
    leaq (%rax, %r13, 8), %rax
    incq %r9
    jmp .Lm1_k
.Lm1_kd:
    movsd %xmm0, (%rsi)
    addq $8, %rsi
    incq %rdx
    jmp .Lm1_j
.Lm1_ni:
    incq %rcx
    jmp .Lm1_i
.Lm1_done:

    # ===== MUL2: F = C * D (nj x nm) * (nm x nl) = nj x nl =====
    movq -16(%rbp), %r12    # nj
    movq -32(%rbp), %r13    # nl
    movq -40(%rbp), %r14    # nm
    movq 40(%rbp),  %r10    # C
    movq 48(%rbp),  %r11    # D
    movq 32(%rbp),  %r8     # F

    xorq %rcx, %rcx
.Lm2_i:
    cmpq %r12, %rcx
    jge .Lm2_done
    movq %rcx, %rax
    imulq %r14, %rax
    leaq (%r10, %rax, 8), %rdi
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%r8, %rax, 8), %rsi
    xorq %rdx, %rdx
.Lm2_j:
    cmpq %r13, %rdx
    jge .Lm2_ni
    xorps %xmm0, %xmm0
    leaq (%r11, %rdx, 8), %rax
    movq %rdi, %rbx
    xorq %r9, %r9
.Lm2_k:
    cmpq %r14, %r9
    jge .Lm2_kd
    movsd (%rbx), %xmm1
    mulsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rbx
    leaq (%rax, %r13, 8), %rax
    incq %r9
    jmp .Lm2_k
.Lm2_kd:
    movsd %xmm0, (%rsi)
    addq $8, %rsi
    incq %rdx
    jmp .Lm2_j
.Lm2_ni:
    incq %rcx
    jmp .Lm2_i
.Lm2_done:

    # ===== MUL3: G = E * F (ni x nj) * (nj x nl) = ni x nl =====
    movq -8(%rbp),  %r12    # ni
    movq -32(%rbp), %r13    # nl
    movq -16(%rbp), %r14    # nj
    movq -48(%rbp), %r10    # E
    movq 32(%rbp),  %r11    # F
    movq 56(%rbp),  %r8     # G

    xorq %rcx, %rcx
.Lm3_i:
    cmpq %r12, %rcx
    jge .Lm3_done
    movq %rcx, %rax
    imulq %r14, %rax
    leaq (%r10, %rax, 8), %rdi
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%r8, %rax, 8), %rsi
    xorq %rdx, %rdx
.Lm3_j:
    cmpq %r13, %rdx
    jge .Lm3_ni
    xorps %xmm0, %xmm0
    leaq (%r11, %rdx, 8), %rax
    movq %rdi, %rbx
    xorq %r9, %r9
.Lm3_k:
    cmpq %r14, %r9
    jge .Lm3_kd
    movsd (%rbx), %xmm1
    mulsd (%rax), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rbx
    leaq (%rax, %r13, 8), %rax
    incq %r9
    jmp .Lm3_k
.Lm3_kd:
    movsd %xmm0, (%rsi)
    addq $8, %rsi
    incq %rdx
    jmp .Lm3_j
.Lm3_ni:
    incq %rcx
    jmp .Lm3_i
.Lm3_done:

    # Epilogue
    addq $48, %rsp
    popq %rax
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
