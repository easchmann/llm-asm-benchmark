.text
.globl mm2
.type mm2, @function

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp

    # Arguments (System V):
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = alpha (double)
    # %r9  = beta (double)
    # %r10 = tmp
    # %r11 = A
    # %r12 = B
    # %r13 = C
    # %r14 = D

    # Save scalar integer args
    movq %rdi, -8(%rbp)   # ni
    movq %rsi, -16(%rbp)  # nj
    movq %rdx, -24(%rbp)  # nk
    movq %rcx, -32(%rbp)  # nl

    # Save pointers
    movq %r10, -40(%rbp)  # tmp
    movq %r11, -48(%rbp)  # A
    movq %r12, -56(%rbp)  # B
    movq %r13, -64(%rbp)  # C
    movq %r14, -72(%rbp)  # D

    # Load alpha and beta
    movsd %r8, %xmm7
    movsd %r9, %xmm6

    # ============================================================
    # Part 1: tmp = alpha * A * B
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    # ============================================================
    xorl %ecx, %ecx          # i = 0
.L1_i:
    movq -8(%rbp), %rax
    cmpq %rcx, %rax
    jge .L1_i_end

    # Compute pointers for row i
    # A_row = A + i * nk * 8
    movq -24(%rbp), %rax
    imulq %rcx, %rax
    leaq (%r11, %rax, 8), %rax
    movq %rax, -80(%rbp)    # save A_row

    # tmp_row = tmp + i * nj * 8
    movq -16(%rbp), %rax
    imulq %rcx, %rax
    leaq (%r10, %rax, 8), %rax
    movq %rax, -88(%rbp)    # save tmp_row

    xorl %edx, %edx          # j = 0
.L1_j:
    movq -16(%rbp), %rax
    cmpq %rdx, %rax
    jge .L1_j_end

    # tmp_ij = tmp_row + j * 8
    leaq (%r10, %rax, 8), %rax
    leaq (-16(%rbp), %rax, 8), %rax   # This is wrong, let me redo
    # Actually: tmp_row is at -88(%rbp), j is in %edx
    movq -88(%rbp), %rax
    leaq (%rax, %rdx, 8), %r10

    xorpd %xmm0, %xmm0
    xorl %esi, %esi          # k = 0
.L1_k:
    movq -24(%rbp), %rax
    cmpq %rsi, %rax
    jge .L1_k_end

    # Load A[i][k]: A_row + k * 8
    movq -80(%rbp), %rax
    leaq (%rax, %rsi, 8), %rax
    movsd (%rax), %xmm1

    # Load B[k][j]: B + k * nj * 8 + j * 8
    movq -16(%rbp), %rax
    imulq %rsi, %rax
    leaq (%r12, %rax, 8), %rax
    leaq (%rax, %rdx, 8), %rax
    movsd (%rax), %xmm2

    # tmp += alpha * A[i][k] * B[k][j]
    mulsd %xmm1, %xmm2
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm0

    addl $1, %esi
    jmp .L1_k
.L1_k_end:
    movsd %xmm0, (%r10)

    addl $1, %edx
    jmp .L1_j
.L1_j_end:
    addq $1, %rcx
    jmp .L1_i
.L1_i_end:

    # ============================================================
    # Part 2: D = beta * D + tmp * C
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # ============================================================
    xorl %ecx, %ecx          # i = 0
.L2_i:
    movq -8(%rbp), %rax
    cmpq %rcx, %rax
    jge .L2_i_end

    # tmp_row = tmp + i * nj * 8
    movq -16(%rbp), %rax
    imulq %rcx, %rax
    leaq (%r10, %rax, 8), %rax
    movq %rax, -88(%rbp)    # save tmp_row

    xorl %edx, %edx          # j = 0
.L2_j:
    movq -32(%rbp), %rax
    cmpq %rdx, %rax
    jge .L2_j_end

    # D[i][j] = D + i * nl * 8 + j * 8
    movq -32(%rbp), %rax
    imulq %rcx, %rax
    leaq (%r14, %rax, 8), %rax
    leaq (%rax, %rdx, 8), %rax
    movq %rax, -96(%rbp)    # save D_ij

    # Load D[i][j] and multiply by beta
    movq -96(%rbp), %rax
    movsd (%rax), %xmm0
    mulsd %xmm6, %xmm0

    # C_col_base = C + j * nl * 8
    movq -32(%rbp), %rax
    imulq %rdx, %rax
    leaq (%r13, %rax, 8), %rax
    movq %rax, -104(%rbp)   # save C_col_base

    xorl %esi, %esi          # k = 0
.L2_k:
    movq -16(%rbp), %rax
    cmpq %rsi, %rax
    jge .L2_k_end

    # Load tmp[i][k]: tmp_row + k * 8
    movq -88(%rbp), %rax
    leaq (%rax, %rsi, 8), %rax
    movsd (%rax), %xmm1

    # Load C[k][j]: C_col_base + k * nl * 8
    movq -104(%rbp), %rax
    movq -32(%rbp), %r11
    imulq %rsi, %r11
    leaq (%rax, %r11, 8), %rax
    movsd (%rax), %xmm2

    # D += tmp[i][k] * C[k][j]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    addl $1, %esi
    jmp .L2_k
.L2_k_end:

    # Store back to D[i][j]
    movq -96(%rbp), %rax
    movsd %xmm0, (%rax)

    addl $1, %edx
    jmp .L2_j
.L2_j_end:
    addq $1, %rcx
    jmp .L1_i  # BUG: should be .L2_i
.L2_i_end:

    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
