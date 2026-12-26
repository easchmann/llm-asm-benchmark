.text
.globl mm3
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Store sizes in callee-saved registers.
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    movq %r8, %rbx           # nm

    # Store matrix pointers on stack (local slots).
    movq %r9, -8(%rbp)       # E
    movq 16(%rbp), %rax
    movq %rax, -16(%rbp)     # A
    movq 24(%rbp), %rax
    movq %rax, -24(%rbp)     # B
    movq 32(%rbp), %rax
    movq %rax, -32(%rbp)     # F
    movq 40(%rbp), %rax
    movq %rax, -40(%rbp)     # C
    movq 48(%rbp), %rax
    movq %rax, -48(%rbp)     # D
    movq 56(%rbp), %rax
    movq %rax, -56(%rbp)     # G

    # ---------- E = A * B ----------
    xorq %rcx, %rcx          # i = 0
.L1_i:
    cmpq %r12, %rcx
    jge .L1_end
    xorq %rsi, %rsi          # j = 0
.L1_j:
    cmpq %r13, %rsi
    jge .L1_next_i

    xorpd %xmm0, %xmm0       # sum = 0.0
    # pA = A + i*nk
    movq -16(%rbp), %rax
    movq %rcx, %rdi
    imulq %r14, %rdi
    leaq (%rax,%rdi,8), %r8
    # pB = B + j
    movq -24(%rbp), %rax
    leaq (%rax,%rsi,8), %r9
    xorq %rdx, %rdx          # k = 0
.L1_k:
    cmpq %r14, %rdx
    jge .L1_store
    movsd (%r8), %xmm1
    mulsd (%r9), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r8             # pA++
    leaq (%r9,%r13,8), %r9   # pB += nj
    incq %rdx
    jmp .L1_k
.L1_store:
    # E[i*nj + j] = sum
    movq -8(%rbp), %rax
    movq %rcx, %rdi
    imulq %r13, %rdi
    addq %rsi, %rdi
    movsd %xmm0, (%rax,%rdi,8)
    incq %rsi
    jmp .L1_j
.L1_next_i:
    incq %rcx
    jmp .L1_i
.L1_end:

    # ---------- F = C * D ----------
    xorq %rcx, %rcx          # i = 0 (0..nj-1)
.L2_i:
    cmpq %r13, %rcx
    jge .L2_end
    xorq %rsi, %rsi          # j = 0 (0..nl-1)
.L2_j:
    cmpq %r15, %rsi
    jge .L2_next_i

    xorpd %xmm0, %xmm0       # sum = 0.0
    # pC = C + i*nm
    movq -40(%rbp), %rax
    movq %rcx, %rdi
    imulq %rbx, %rdi
    leaq (%rax,%rdi,8), %r8
    # pD = D + j
    movq -48(%rbp), %rax
    leaq (%rax,%rsi,8), %r9
    xorq %rdx, %rdx          # k = 0
.L2_k:
    cmpq %rbx, %rdx
    jge .L2_store
    movsd (%r8), %xmm1
    mulsd (%r9), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r8             # pC++
    leaq (%r9,%r15,8), %r9   # pD += nl
    incq %rdx
    jmp .L2_k
.L2_store:
    # F[i*nl + j] = sum
    movq -32(%rbp), %rax
    movq %rcx, %rdi
    imulq %r15, %rdi
    addq %rsi, %rdi
    movsd %xmm0, (%rax,%rdi,8)
    incq %rsi
    jmp .L2_j
.L2_next_i:
    incq %rcx
    jmp .L2_i
.L2_end:

    # ---------- G = E * F ----------
    xorq %rcx, %rcx          # i = 0 (0..ni-1)
.L3_i:
    cmpq %r12, %rcx
    jge .L3_end
    xorq %rsi, %rsi          # j = 0 (0..nl-1)
.L3_j:
    cmpq %r15, %rsi
    jge .L3_next_i

    xorpd %xmm0, %xmm0       # sum = 0.0
    # pE = E + i*nj
    movq -8(%rbp), %rax
    movq %rcx, %rdi
    imulq %r13, %rdi
    leaq (%rax,%rdi,8), %r8
    # pF = F + j
    movq -32(%rbp), %rax
    leaq (%rax,%rsi,8), %r9
    xorq %rdx, %rdx          # k = 0 (0..nj-1)
.L3_k:
    cmpq %r13, %rdx
    jge .L3_store
    movsd (%r8), %xmm1
    mulsd (%r9), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r8             # pE++
    leaq (%r9,%r15,8), %r9   # pF += nl
    incq %rdx
    jmp .L3_k
.L3_store:
    # G[i*nl + j] = sum
    movq -56(%rbp), %rax
    movq %rcx, %rdi
    imulq %r15, %rdi
    addq %rsi, %rdi
    movsd %xmm0, (%rax,%rdi,8)
    incq %rsi
    jmp .L3_j
.L3_next_i:
    incq %rcx
    jmp .L3_i
.L3_end:

    # Epilogue
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
