    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $40, %rsp

    # Save pointer args to stack
    movq %rdi, -8(%rbp)   # ni
    movq %rsi, -16(%rbp)  # nj
    movq %rdx, -24(%rbp)  # nk
    movq %rcx, -32(%rbp)  # nl

    # D at 32(%rbp), C at 24(%rbp), B at 16(%rbp), A at %r9
    # tmp at %r8

    # === PART 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ===

    movq %rdi, %rbx       # rbx = ni
    movq %rsi, %r12       # r12 = nj
    movq %rdx, %r13       # r13 = nk
    movq %rcx, %r14       # r14 = nl
    movq %r8, %r15        # r15 = tmp
    movq %r9, %rbx        # rbx = A (overwrite ni temporarily, will reload)
    # Actually let's use registers properly.

    # Reload: we need ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D
    # Let's just reload all from stack right now.
    # rdi still = ni (was saved but not clobbered)
    # rsi still = nj? Actually we didn't clobber rsi either.
    # rdx still = nk? Not clobbered.
    # rcx still = nl? Not clobbered.
    # r8 still = tmp.
    # r9 still = A.

    # So reload all readily:
    movq %rdi, %rbx       # rbx = ni
    movq %rsi, %r12       # r12 = nj
    movq %rdx, %r13       # r13 = nk
    movq %rcx, %r14       # r14 = nl
    movq %r8, %r15        # r15 = tmp
    # r9 = A (still)
    movq 16(%rbp), %rax
    movq %rax, -8(%rbp)   # stash B
    movq 24(%rbp), %rax
    movq %rax, -16(%rbp)  # stash C
    movq 32(%rbp), %rax
    movq %rax, -24(%rbp)  # stash D

    movsd %xmm0, %xmm12   # alpha
    movsd %xmm1, %xmm13   # beta

    xorq %r8, %r8         # i = 0
.L_i1:
    cmpq %rbx, %r8
    jge .L_i1_end

    # Arow = A + i*nk*8
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r9,%rax,8), %rsi   # rsi = &A[i][0]

    xorq %r10, %r10           # j = 0
.L_j1:
    cmpq %r12, %r10
    jge .L_j1_end

    # Bcol = B + j*8
    movq -8(%rbp), %r11
    leaq (%r11,%r10,8), %rdi  # rdi = &B[0][j]

    # dot product over k
    xorps %xmm0, %xmm0
    movq %rsi, %rcx           # A walker
    movq %rdi, %rdx           # B walker
    movq %r13, %rax
    testq %rax, %rax
    jz .L_store1

.L_k1:
    movsd (%rcx), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rcx
    leaq (%rdx,%r12,8), %rdx  # B += nj doubles
    decq %rax
    jnz .L_k1

.L_store1:
    mulsd %xmm12, %xmm0       # * alpha
    movq %r8, %rax
    imulq %r12, %rax
    addq %r10, %rax
    movsd %xmm0, (%r15,%rax,8)

    incq %r10
    jmp .L_j1
.L_j1_end:
    incq %r8
    jmp .L_i1
.L_i1_end:

    # === PART 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] ===

    xorq %r8, %r8         # i = 0
.L_i2:
    cmpq %rbx, %r8
    jge .L_i2_end

    # tmprow = tmp + i*nj*8
    movq %r8, %rax
    imulq %r12, %rax
    leaq (%r15,%rax,8), %rsi  # rsi = &tmp[i][0]

    # Drow = D + i*nl*8
    movq %r8, %rax
    imulq %r14, %rax
    movq -24(%rbp), %r11
    leaq (%r11,%rax,8), %r11  # r11 = &D[i][0]

    xorq %r10, %r10           # j = 0
.L_j2:
    cmpq %r14, %r10
    jge .L_j2_end

    # Ccol = C + j*8
    movq -16(%rbp), %rcx
    leaq (%rcx,%r10,8), %rdi  # rdi = &C[0][j]

    # dot product over k = 0..nj-1
    xorps %xmm0, %xmm0
    movq %rsi, %rdx           # tmp walker
    movq %r12, %rax
    testq %rax, %rax
    jz .L_store2

.L_k2:
    movsd (%rdx), %xmm1
    mulsd (%rdi), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rdx
    leaq (%rdi,%r14,8), %rdi  # C += nl doubles
    decq %rax
    jnz .L_k2

.L_store2:
    movsd (%r11,%r10,8), %xmm1
    mulsd %xmm13, %xmm1       # * beta
    addsd %xmm0, %xmm1        # + sum
    movsd %xmm1, (%r11,%r10,8)

    incq %r10
    jmp .L_j2
.L_j2_end:
    incq %r8
    jmp .L_i2
.L_i2_end:

    # Epilogue
    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm2, .-mm2
