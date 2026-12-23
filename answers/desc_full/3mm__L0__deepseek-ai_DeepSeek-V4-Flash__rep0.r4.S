.text
.globl mm3
mm3:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $64, %rsp

    # Save sizes in callee-saved registers
    movq %rdi, %r14         # ni
    movq %rsi, %r15         # nj
    movq %rdx, %r12         # nk
    movq %rcx, %r13         # nl
    movq %r8,  %rbx         # nm

    # Load pointers from stack and save them
    # Arguments on stack: E=16(%rbp), A=24(%rbp), B=32(%rbp), F=40(%rbp), C=48(%rbp), D=56(%rbp), G=64(%rbp)
    movq 16(%rbp), %rax     # E
    movq %rax, 0(%rsp)
    movq 24(%rbp), %rax     # A
    movq %rax, 8(%rsp)
    movq 32(%rbp), %rax     # B
    movq %rax, 16(%rsp)
    movq 40(%rbp), %rax     # F
    movq %rax, 24(%rsp)
    movq 48(%rbp), %rax     # C
    movq %rax, 32(%rsp)
    movq 56(%rbp), %rax     # D
    movq %rax, 40(%rsp)
    movq 64(%rbp), %rax     # G
    movq %rax, 48(%rsp)

    # ---- Compute E = A * B (ni x nj) ----
    xorq %r8, %r8           # i = 0
.L1_i:
    cmpq %r14, %r8
    jge .L1_done
    xorq %r9, %r9           # j = 0
.L1_j:
    cmpq %r15, %r9
    jge .L1_j_done

    # index = i*nj + j
    movq %r8, %rsi
    imulq %r15, %rsi
    addq  %r9, %rsi
    movq 0(%rsp), %rdi      # E
    movq $0, (%rdi,%rsi,8)  # E[i][j] = 0

    xorq %rcx, %rcx         # k = 0
.L1_k:
    cmpq %r12, %rcx
    jge .L1_k_done

    # A[i*nk + k]
    movq %r8, %rdx
    imulq %r12, %rdx
    addq  %rcx, %rdx
    movq 8(%rsp), %rax      # A
    movsd (%rax,%rdx,8), %xmm0

    # B[k*nj + j]
    movq %rcx, %rdx
    imulq %r15, %rdx
    addq  %r9, %rdx
    movq 16(%rsp), %rax     # B
    movsd (%rax,%rdx,8), %xmm1

    mulsd %xmm1, %xmm0
    addsd (%rdi,%rsi,8), %xmm0
    movsd %xmm0, (%rdi,%rsi,8)

    incq %rcx
    jmp .L1_k
.L1_k_done:
    incq %r9
    jmp .L1_j
.L1_j_done:
    incq %r8
    jmp .L1_i
.L1_done:

    # ---- Compute F = C * D (nj x nl) ----
    xorq %r8, %r8           # i = 0
.L2_i:
    cmpq %r15, %r8
    jge .L2_done
    xorq %r9, %r9           # j = 0
.L2_j:
    cmpq %r13, %r9
    jge .L2_j_done

    # index = i*nl + j
    movq %r8, %rsi
    imulq %r13, %rsi
    addq  %r9, %rsi
    movq 24(%rsp), %rdi     # F
    movq $0, (%rdi,%rsi,8)  # F[i][j] = 0

    xorq %rcx, %rcx         # k = 0
.L2_k:
    cmpq %rbx, %rcx
    jge .L2_k_done

    # C[i*nm + k]
    movq %r8, %rdx
    imulq %rbx, %rdx
    addq  %rcx, %rdx
    movq 32(%rsp), %rax     # C
    movsd (%rax,%rdx,8), %xmm0

    # D[k*nl + j]
    movq %rcx, %rdx
    imulq %r13, %rdx
    addq  %r9, %rdx
    movq 40(%rsp), %rax     # D
    movsd (%rax,%rdx,8), %xmm1

    mulsd %xmm1, %xmm0
    addsd (%rdi,%rsi,8), %xmm0
    movsd %xmm0, (%rdi,%rsi,8)

    incq %rcx
    jmp .L2_k
.L2_k_done:
    incq %r9
    jmp .L2_j
.L2_j_done:
    incq %r8
    jmp .L2_i
.L2_done:

    # ---- Compute G = E * F (ni x nl) ----
    xorq %r8, %r8           # i = 0
.L3_i:
    cmpq %r14, %r8
    jge .L3_done
    xorq %r9, %r9           # j = 0
.L3_j:
    cmpq %r13, %r9
    jge .L3_j_done

    # index = i*nl + j
    movq %r8, %rsi
    imulq %r13, %rsi
    addq  %r9, %rsi
    movq 48(%rsp), %rdi     # G
    movq $0, (%rdi,%rsi,8)  # G[i][j] = 0

    xorq %rcx, %rcx         # k = 0
.L3_k:
    cmpq %r15, %rcx
    jge .L3_k_done

    # E[i*nj + k]
    movq %r8, %rdx
    imulq %r15, %rdx
    addq  %rcx, %rdx
    movq 0(%rsp), %rax      # E
    movsd (%rax,%rdx,8), %xmm0

    # F[k*nl + j]
    movq %rcx, %rdx
    imulq %r13, %rdx
    addq  %r9, %rdx
    movq 24(%rsp), %rax     # F
    movsd (%rax,%rdx,8), %xmm1

    mulsd %xmm1, %xmm0
    addsd (%rdi,%rsi,8), %xmm0
    movsd %xmm0, (%rdi,%rsi,8)

    incq %rcx
    jmp .L3_k
.L3_k_done:
    incq %r9
    jmp .L3_j
.L3_j_done:
    incq %r8
    jmp .L3_i
.L3_done:

    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
