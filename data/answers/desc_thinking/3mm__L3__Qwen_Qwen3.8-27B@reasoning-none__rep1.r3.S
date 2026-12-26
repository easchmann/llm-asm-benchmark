	.text
	.globl mm3
	.p2align 4

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    subq    $64, %rsp

    # Save arguments to callee-saved registers
    movq    %rdi, %r12    # ni
    movq    %rsi, %r13    # nj
    movq    %rdx, %r14    # nk
    movq    %rcx, %r15    # nl
    movq    %r8,  %rbx    # nm

    # Save pointers to stack (relative to rbp)
    movq    %r9,    -8(%rbp)    # E
    movq    104(%rsp), %r11
    movq    %r11,   -16(%rbp)   # A
    movq    112(%rsp), %rcx
    movq    %rcx,   -24(%rbp)   # B
    movq    120(%rsp), %rdx
    movq    %rdx,   -32(%rbp)   # F
    movq    128(%rsp), %rsi
    movq    %rsi,   -40(%rbp)   # C
    movq    136(%rsp), %rdi
    movq    %rdi,   -48(%rbp)   # D
    movq    144(%rsp), %rax
    movq    %rax,   -56(%rbp)   # G

    # Compute E = A * B (E is ni x nj, A is ni x nk, B is nk x nj)
    xorq    %r8, %r8       # i
.L1_i:
    cmpq    %r12, %r8
    jge     .L1_done
    xorq    %r9, %r9       # j
.L1_j:
    cmpq    %r13, %r9
    jge     .L1_next_i
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax     # k
.L1_k:
    cmpq    %r14, %rax
    jge     .L1_k_done
    # Load A[i][k]
    movq    %r8, %r10
    imulq   %r14, %r10
    addq    %rax, %r10
    shlq    $3, %r10
    movq    -16(%rbp), %r11
    movsd   (%r11, %r10, 1), %xmm1
    # Load B[k][j]
    movq    %rax, %r10
    imulq   %r13, %r10
    addq    %r9, %r10
    shlq    $3, %r10
    movq    -24(%rbp), %r11
    movsd   (%r11, %r10, 1), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L1_k
.L1_k_done:
    # Store E[i][j]
    movq    %r8, %r10
    imulq   %r13, %r10
    addq    %r9, %r10
    shlq    $3, %r10
    movq    -8(%rbp), %r11
    movsd   %xmm0, (%r11, %r10, 1)
    incq    %r9
    jmp     .L1_j
.L1_next_i:
    incq    %r8
    jmp     .L1_i
.L1_done:

    # Compute F = C * D (F is nj x nl, C is nj x nm, D is nm x nl)
    xorq    %r8, %r8       # i (over nj)
.L2_i:
    cmpq    %r13, %r8
    jge     .L2_done
    xorq    %r9, %r9       # j (over nl)
.L2_j:
    cmpq    %r15, %r9
    jge     .L2_next_i
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax     # k (over nm)
.L2_k:
    cmpq    %rbx, %rax
    jge     .L2_k_done
    # Load C[i][k]
    movq    %r8, %r10
    imulq   %rbx, %r10
    addq    %rax, %r10
    shlq    $3, %r10
    movq    -40(%rbp), %r11
    movsd   (%r11, %r10, 1), %xmm1
    # Load D[k][j]
    movq    %rax, %r10
    imulq   %r15, %r10
    addq    %r9, %r10
    shlq    $3, %r10
    movq    -48(%rbp), %r11
    movsd   (%r11, %r10, 1), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L2_k
.L2_k_done:
    # Store F[i][j]
    movq    %r8, %r10
    imulq   %r15, %r10
    addq    %r9, %r10
    shlq    $3, %r10
    movq    -32(%rbp), %r11
    movsd   %xmm0, (%r11, %r10, 1)
    incq    %r9
    jmp     .L2_j
.L2_next_i:
    incq    %r8
    jmp     .L2_i
.L2_done:

    # Compute G = E * F (G is ni x nl, E is ni x nj, F is nj x nl)
    xorq    %r8, %r8       # i (over ni)
.L3_i:
    cmpq    %r12, %r8
    jge     .L3_done
    xorq    %r9, %r9       # j (over nl)
.L3_j:
    cmpq    %r15, %r9
    jge     .L3_next_i
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax     # k (over nj)
.L3_k:
    cmpq    %r13, %rax
    jge     .L3_k_done
    # Load E[i][k]
    movq    %r8, %r10
    imulq   %r13, %r10
    addq    %rax, %r10
    shlq    $3, %r10
    movq    -8(%rbp), %r11
    movsd   (%r11, %r10, 1), %xmm1
    # Load F[k][j]
    movq    %rax, %r10
    imulq   %r15, %r10
    addq    %r9, %r10
    shlq    $3, %r10
    movq    -32(%rbp), %r11
    movsd   (%r11, %r10, 1), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .L3_k
.L3_k_done:
    # Store G[i][j]
    movq    %r8, %r10
    imulq   %r15, %r10
    addq    %r9, %r10
    shlq    $3, %r10
    movq    -56(%rbp), %r11
    movsd   %xmm0, (%r11, %r10, 1)
    incq    %r9
    jmp     .L3_j
.L3_next_i:
    incq    %r8
    jmp     .L3_i
.L3_done:

    addq    $64, %rsp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
