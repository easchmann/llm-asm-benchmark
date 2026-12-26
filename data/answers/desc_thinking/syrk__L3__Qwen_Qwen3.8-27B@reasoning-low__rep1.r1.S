.globl syrk
.type syrk, @function

syrk:
    # System V calling convention:
    # %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta, %rdx = C, %rcx = A

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx       # n
    mov  %rsi, %r12       # m
    mov  %rdx, %r13       # C
    mov  %rcx, %r14       # A
    # %xmm0 = alpha, %xmm1 = beta

    mov  $0, %r15         # i = 0

.syrk_i_loop:
    cmp  %rbx, %r15
    jae  .syrk_done       # if i >= n, done

    # r8 = pointer to A[i] (row i of A)
    mov  %r15, %rax
    imul %r12, %rax
    sal  $3, %rax
    lea  (%r14, %rax), %r8

    # rdx = pointer to C[i] (row i of C)
    mov  %r15, %rax
    imul %rbx, %rax
    sal  $3, %rax
    lea  (%r13, %rax), %rdx

    mov  $0, %r11         # j = 0

.syrk_j_loop:
    cmp  %r15, %r11       # computes j - i
    ja   .syrk_next_i     # if j > i (unsigned), move to next i

    # r9 = pointer to A[j] (row j of A)
    mov  %r11, %rax
    imul %r12, %rax
    sal  $3, %rax
    lea  (%r14, %rax), %r9

    # Compute dot = sum_k A[i][k] * A[j][k]
    xorpd %xmm2, %xmm2
    mov   $0, %r10        # k = 0

.syrk_k_loop:
    cmp  %r12, %r10
    jae  .syrk_k_done

    movsd (%r8, %r10, 8), %xmm3
    mulsd (%r9, %r10, 8), %xmm3
    addsd %xmm3, %xmm2

    incq %r10
    jmp  .syrk_k_loop

.syrk_k_done:
    # C[i][j] = beta * C[i][j] + alpha * dot
    movsd (%rdx, %r11, 8), %xmm3
    mulsd %xmm1, %xmm3       # xmm3 = beta * C[i][j]
    mulsd %xmm0, %xmm2       # xmm2 = alpha * dot
    addsd %xmm2, %xmm3       # xmm3 = beta*C[i][j] + alpha*dot
    movsd %xmm3, (%rdx, %r11, 8)

    incq %r11
    jmp  .syrk_j_loop

.syrk_next_i:
    incq %r15
    jmp  .syrk_i_loop

.syrk_done:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

.size syrk, .-syrk
