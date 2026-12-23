.text
.globl mm3

mm3:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10
    pushq %rbp
    subq $104, %rsp

    # Save all arguments to local stack
    # Entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    #        original [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
    # After prologue: 8 pushes (64) + 104 = 168 below original rsp
    #   A at 176(%rsp), B at 184(%rsp), F at 192(%rsp)
    #   C at 200(%rsp), D at 208(%rsp), G at 216(%rsp)

    movq %rdi, 0(%rsp)         # ni
    movq %rsi, 8(%rsp)         # nj
    movq %rdx, 16(%rsp)        # nk
    movq %rcx, 24(%rsp)        # nl
    movq %r8, 32(%rsp)         # nm
    movq %r9, 40(%rsp)         # E
    movq 176(%rsp), %rax
    movq %rax, 48(%rsp)        # A
    movq 184(%rsp), %rax
    movq %rax, 56(%rsp)        # B
    movq 192(%rsp), %rax
    movq %rax, 64(%rsp)        # F
    movq 200(%rsp), %rax
    movq %rax, 72(%rsp)        # C
    movq 208(%rsp), %rax
    movq %rax, 80(%rsp)        # D
    movq 216(%rsp), %rax
    movq %rax, 88(%rsp)        # G

    # ===== Matmul 1: E[ni][nj] = A[ni][nk] * B[nk][nj] =====
    # m=ni, n=nj, k=nk
    movq 0(%rsp), %r11        # m = ni
    movq 8(%rsp), %r14        # n = nj
    movq 16(%rsp), %r15       # k = nk
    movq 48(%rsp), %rbx       # A
    movq 56(%rsp), %r12       # B
    movq 40(%rsp), %r13       # E

    xorq %rax, %rax
.Lmm1_i:
    cmpq %r11, %rax
    jge .Lmm1_i_end
    movq %r15, %rdx
    imulq %rax, %rdx
    leaq (%rbx, %rdx, 8), %r8
    movq %r14, %rdx
    imulq %rax, %rdx
    leaq (%r13, %rdx, 8), %r10
    xorq %rcx, %rcx
.Lmm1_j:
    cmpq %r14, %rcx
    jge .Lmm1_j_end
    leaq (%r12, %rcx, 8), %r9
    xorpd %xmm0, %xmm0
    movq %r15, %rdx
.Lmm1_p:
    movsd (%r8), %xmm1
    movsd (%r9), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r8
    leaq (%r9, %r14, 8), %r9
    decq %rdx
    jnz .Lmm1_p
    movsd %xmm0, (%r10, %rcx, 8)
    incq %rcx
    jmp .Lmm1_j
.Lmm1_j_end:
    incq %rax
    jmp .Lmm1_i
.Lmm1_i_end:

    # ===== Matmul 2: F[nj][nl] = C[nj][nm] * D[nm][nl] =====
    # m=nj, n=nl, k=nm
    movq 8(%rsp), %r11        # m = nj
    movq 24(%rsp), %r14       # n = nl
    movq 32(%rsp), %r15       # k = nm
    movq 72(%rsp), %rbx       # C
    movq 80(%rsp), %r12       # D
    movq 64(%rsp), %r13       # F

    xorq %rax, %rax
.Lmm2_i:
    cmpq %r11, %rax
    jge .Lmm2_i_end
    movq %r15, %rdx
    imulq %rax, %rdx
    leaq (%rbx, %rdx, 8), %r8
    movq %r14, %rdx
    imulq %rax, %rdx
    leaq (%r13, %rdx, 8), %r10
    xorq %rcx, %rcx
.Lmm2_j:
    cmpq %r14, %rcx
    jge .Lmm2_j_end
    leaq (%r12, %rcx, 8), %r9
    xorpd %xmm0, %xmm0
    movq %r15, %rdx
.Lmm2_p:
    movsd (%r8), %xmm1
    movsd (%r9), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r8
    leaq (%r9, %r14, 8), %r9
    decq %rdx
    jnz .Lmm2_p
    movsd %xmm0, (%r10, %rcx, 8)
    incq %rcx
    jmp .Lmm2_j
.Lmm2_j_end:
    incq %rax
    jmp .Lmm2_i
.Lmm2_i_end:

    # ===== Matmul 3: G[ni][nl] = E[ni][nj] * F[nj][nl] =====
    # m=ni, n=nl, k=nj
    movq 0(%rsp), %r11        # m = ni
    movq 24(%rsp), %r14       # n = nl
    movq 8(%rsp), %r15        # k = nj
    movq 40(%rsp), %rbx       # E
    movq 64(%rsp), %r12       # F
    movq 88(%rsp), %r13       # G

    xorq %rax, %rax
.Lmm3_i:
    cmpq %r11, %rax
    jge .Lmm3_i_end
    movq %r15, %rdx
    imulq %rax, %rdx
    leaq (%rbx, %rdx, 8), %r8
    movq %r14, %rdx
    imulq %rax, %rdx
    leaq (%r13, %rdx, 8), %r10
    xorq %rcx, %rcx
.Lmm3_j:
    cmpq %r14, %rcx
    jge .Lmm3_j_end
    leaq (%r12, %rcx, 8), %r9
    xorpd %xmm0, %xmm0
    movq %r15, %rdx
.Lmm3_p:
    movsd (%r8), %xmm1
    movsd (%r9), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r8
    leaq (%r9, %r14, 8), %r9
    decq %rdx
    jnz .Lmm3_p
    movsd %xmm0, (%r10, %rcx, 8)
    incq %rcx
    jmp .Lmm3_j
.Lmm3_j_end:
    incq %rax
    jmp .Lmm3_i
.Lmm3_i_end:

    addq $104, %rsp
    popq %rbp
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
