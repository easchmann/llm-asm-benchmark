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
    subq $64, %rsp                    # space for locals

    # Save arguments to stack
    movq %rdi, -8(%rbp)               # ni
    movq %rsi, -16(%rbp)              # nj
    movq %rdx, -24(%rbp)              # nk
    movq %rcx, -32(%rbp)              # nl
    movq %r8, -40(%rbp)               # nm
    movq %r9, -48(%rbp)               # E

    # Load stack arguments (after return address + saved rbp)
    movq 16(%rbp), %rax               # A
    movq %rax, -56(%rbp)
    movq 24(%rbp), %rax               # B
    movq %rax, -64(%rbp)
    movq 32(%rbp), %rax               # F
    movq %rax, -72(%rbp)
    movq 40(%rbp), %rax               # C
    movq %rax, -80(%rbp)
    movq 48(%rbp), %rax               # D
    movq %rax, -88(%rbp)
    movq 56(%rbp), %rax               # G
    movq %rax, -96(%rbp)

    # ---- First product: E = A * B  (ni x nj) ----
    movq -8(%rbp), %r8                # i
    xorl %r12d, %r12d                 # zero r12 for later use
.L_first_i:
    testq %r8, %r8
    jle .L_first_done
    movq -16(%rbp), %r9               # j
.L_first_j:
    testq %r9, %r9
    jle .L_first_next_i
    # compute dot product for E[i][j]
    pxor %xmm1, %xmm1
    movq -24(%rbp), %r10              # nk
    # E[i][j] pointer
    movq -48(%rbp), %rdi
    movq %r8, %rax
    imulq %r9, %rax                   # wait? i*nj? No, we have multiple loops.
    # Actually, pointer for E: E + (i*nj + j)*8
    movq -16(%rbp), %rax              # nj
    imulq %r8, %rax                   # i*nj
    addq %r9, %rax                    # i*nj + j
    leaq (%rdi,%rax,8), %r13          # E index

    # A row pointer: A + i*nk
    movq -56(%rbp), %rdi
    movq -24(%rbp), %rax              # nk
    imulq %r8, %rax                   # i*nk
    leaq (%rdi,%rax,8), %r14

    # B row pointer for column j: B + k*nj + j, we'll need col j
    # We'll loop k
    xorl %ecx, %ecx                   # k
.L_first_k:
    movsd (%r14,%rcx,8), %xmm2        # A[i][k]
    movq %rcx, %rdx
    imulq %r9, %rdx                   # k*nj? No, we need k*nj + j
    # B pointer: B + (k*nj + j)
    movq -64(%rbp), %rdi
    movq -16(%rbp), %rax              # nj
    imulq %rcx, %rax                  # k*nj
    addq %r9, %rax                    # k*nj + j
    mulsd (%rdi,%rax,8), %xmm2
    addpd %xmm2, %xmm1
    incq %rcx
    cmpq %r10, %rcx
    jl .L_first_k
    movsd %xmm1, (%r13)
    decq %r9
    jmp .L_first_j
.L_first_next_i:
    decq %r8
    jmp .L_first_i
.L_first_done:

    # ---- Second product: F = C * D  (nj x nl) ----
    movq -16(%rbp), %r8               # i over nj
.L_second_i:
    testq %r8, %r8
    jle .L_second_done
    movq -32(%rbp), %r9               # j over nl
.L_second_j:
    testq %r9, %r9
    jle .L_second_next_i
    pxor %xmm1, %xmm1
    movq -40(%rbp), %r10              # nm

    # F[i][j] = C[i][*] dot D[*][j]
    # F pointer: F + (i*nl + j)*8
    movq -72(%rbp), %rdi
    movq -32(%rbp), %rax              # nl
    imulq %r8, %rax                   # i*nl
    addq %r9, %rax                    # i*nl + j
    leaq (%rdi,%rax,8), %r13

    # C row pointer: C + i*nm
    movq -80(%rbp), %rdi
    movq -40(%rbp), %rax              # nm
    imulq %r8, %rax                   # i*nm
    leaq (%rdi,%rax,8), %r14

    xorl %ecx, %ecx                   # k
.L_second_k:
    movsd (%r14,%rcx,8), %xmm2        # C[i][k]
    # D[k][j]: D + (k*nl + j)
    movq -88(%rbp), %rdi
    movq -32(%rbp), %rax              # nl
    imulq %rcx, %rax                  # k*nl
    addq %r9, %rax                    # k*nl + j
    mulsd (%rdi,%rax,8), %xmm2
    addpd %xmm2, %xmm1
    incq %rcx
    cmpq %r10, %rcx
    jl .L_second_k
    movsd %xmm1, (%r13)
    decq %r9
    jmp .L_second_j
.L_second_next_i:
    decq %r8
    jmp .L_second_i
.L_second_done:

    # ---- Third product: G = E * F  (ni x nl) ----
    movq -8(%rbp), %r8                # i
.L_third_i:
    testq %r8, %r8
    jle .L_third_done
    movq -32(%rbp), %r9               # j
.L_third_j:
    testq %r9, %r9
    jle .L_third_next_i
    pxor %xmm1, %xmm1
    movq -16(%rbp), %r10              # nj (inner dimension)

    # G[i][j] = E[i][*] dot F[*][j]
    movq -96(%rbp), %rdi
    movq -32(%rbp), %rax              # nl
    imulq %r8, %rax                   # i*nl
    addq %r9, %rax                    # i*nl + j
    leaq (%rdi,%rax,8), %r13

    # E row pointer: E + i*nj
    movq -48(%rbp), %rdi
    movq -16(%rbp), %rax              # nj
    imulq %r8, %rax                   # i*nj
    leaq (%rdi,%rax,8), %r14

    xorl %ecx, %ecx                   # k
.L_third_k:
    movsd (%r14,%rcx,8), %xmm2        # E[i][k]
    # F[k][j]: F + (k*nl + j)
    movq -72(%rbp), %rdi
    movq -32(%rbp), %rax              # nl
    imulq %rcx, %rax                  # k*nl
    addq %r9, %rax                    # k*nl + j
    mulsd (%rdi,%rax,8), %xmm2
    addpd %xmm2, %xmm1
    incq %rcx
    cmpq %r10, %rcx
    jl .L_third_k
    movsd %xmm1, (%r13)
    decq %r9
    jmp .L_third_j
.L_third_next_i:
    decq %r8
    jmp .L_third_i
.L_third_done:

    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
