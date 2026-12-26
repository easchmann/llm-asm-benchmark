.code64
.globl mm2
.text
.p2align 4
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Argument mapping (System V x86-64):
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, [rsp+56]=B, [rsp+64]=C, [rsp+72]=D

    movq %r8, %r10          # r10 = tmp
    movq %r9, %r11          # r11 = A
    movq 56(%rsp), %r12     # r12 = B
    movq 64(%rsp), %r13     # r13 = C
    movq 72(%rsp), %r14     # r14 = D

    movsd %xmm0, %xmm2      # xmm2 = alpha
    movsd %xmm1, %xmm3      # xmm3 = beta

    # Precompute nj*8 (stride for B rows)
    movq %rsi, %rbp
    salq $3, %rbp           # rbp = nj * 8

    # ========== Phase 1: tmp = alpha * A * B ==========
    xorq %r15, %r15         # i = 0
.p1_i:
    cmpq %rdi, %r15
    jge .p1_done

    xorq %rax, %rax         # j = 0
.p1_j:
    cmpq %rsi, %rax
    jge .p1_next_i

    xorps %xmm0, %xmm0      # sum = 0.0
    xorq %rbx, %rbx         # k = 0

    # A pointer: &A[i*nk]
    movq %r15, %r9
    imulq %rdx, %r9
    salq $3, %r9
    leaq (%r11,%r9), %r9

    # B pointer: &B[j]
    leaq (%r12,%rax,8), %r8

.p1_k:
    cmpq %rdx, %rbx
    jge .p1_k_done
    movsd (%r9), %xmm4
    movsd (%r8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm0
    addq $8, %r9
    addq %rbp, %r8
    incq %rbx
    jmp .p1_k
.p1_k_done:

    # Store: tmp[i*nj + j] = alpha * sum
    movq %r15, %r9
    imulq %rsi, %r9         # r9 = i * nj
    addq %rax, %r9          # r9 = i * nj + j
    salq $3, %r9            # r9 = (i * nj + j) * 8
    leaq (%r10,%r9), %r9
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%r9)

    incq %rax
    jmp .p1_j
.p1_next_i:
    incq %r15
    jmp .p1_i
.p1_done:

    # ========== Phase 2: D = beta*D + tmp * C ==========
    # r12 no longer needed for B; reuse for nl*8
    movq %rcx, %r12
    salq $3, %r12           # r12 = nl * 8

    xorq %r15, %r15         # i = 0
.p2_i:
    cmpq %rdi, %r15
    jge .p2_done

    xorq %rax, %rax         # j = 0
.p2_j:
    cmpq %rcx, %rax
    jge .p2_next_i

    xorps %xmm0, %xmm0      # sum = 0.0
    xorq %rbx, %rbx         # k = 0

    # tmp pointer: &tmp[i*nj]
    movq %r15, %r9
    imulq %rsi, %r9
    salq $3, %r9
    leaq (%r10,%r9), %r9

    # C pointer: &C[j]
    leaq (%r13,%rax,8), %r8

.p2_k:
    cmpq %rsi, %rbx
    jge .p2_k_done
    movsd (%r9), %xmm4
    movsd (%r8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm0
    addq $8, %r9
    addq %r12, %r8
    incq %rbx
    jmp .p2_k
.p2_k_done:

    # D[i*nl + j] = beta * D[i*nl + j] + sum
    movq %r15, %r9
    imulq %rcx, %r9         # r9 = i * nl
    addq %rax, %r9          # r9 = i * nl + j
    salq $3, %r9            # r9 = (i * nl + j) * 8
    leaq (%r14,%r9), %r9
    movsd (%r9), %xmm1
    mulsd %xmm3, %xmm1      # beta * D[i][j]
    addsd %xmm1, %xmm0      # sum + beta*D[i][j]
    movsd %xmm0, (%r9)

    incq %rax
    jmp .p2_j
.p2_next_i:
    incq %r15
    jmp .p2_i
.p2_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
