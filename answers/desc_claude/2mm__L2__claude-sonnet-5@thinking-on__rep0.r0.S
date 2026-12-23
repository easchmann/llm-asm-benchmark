    .text
    .globl mm2
    .type mm2,@function
mm2:
    # Save callee-saved registers we will use as persistent storage
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Incoming args:
    #   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = tmp, r9 = A
    #   xmm0 = alpha, xmm1 = beta
    #   stack: [rsp+56]=B, [rsp+64]=C, [rsp+72]=D  (after 6 pushes = 48 bytes)

    mov %rdi, %r12      # ni
    mov %rsi, %r13      # nj
    mov %rdx, %r14      # nk
    mov %rcx, %r15      # nl
    mov %r8,  %rbx      # tmp
    mov %r9,  %rbp      # A

    mov 56(%rsp), %r9    # B
    mov 64(%rsp), %r10   # C
    mov 72(%rsp), %r11   # D

    # ---------------------------------------------------------------
    # Loop 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ---------------------------------------------------------------
    xorq %r8, %r8          # i = 0
.L1_i:
    cmp %r12, %r8
    jge .L1_end
    xorq %rcx, %rcx        # j = 0
.L1_j:
    cmp %r13, %rcx
    jge .L1_j_end
    pxor %xmm2, %xmm2      # sum = 0
    xorq %rdx, %rdx        # k = 0
.L1_k:
    cmp %r14, %rdx
    jge .L1_k_end

    mov %r8, %rax
    imul %r14, %rax        # rax = i*nk
    add %rdx, %rax         # rax = i*nk + k
    movsd (%rbp,%rax,8), %xmm3    # A[i][k]

    mov %rdx, %rsi
    imul %r13, %rsi        # rsi = k*nj
    add %rcx, %rsi         # rsi = k*nj + j
    movsd (%r9,%rsi,8), %xmm4     # B[k][j]

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    inc %rdx
    jmp .L1_k
.L1_k_end:
    mulsd %xmm0, %xmm2     # sum *= alpha

    mov %r8, %rax
    imul %r13, %rax        # rax = i*nj
    add %rcx, %rax         # rax = i*nj + j
    movsd %xmm2, (%rbx,%rax,8)    # tmp[i][j] = sum

    inc %rcx
    jmp .L1_j
.L1_j_end:
    inc %r8
    jmp .L1_i
.L1_end:

    # ---------------------------------------------------------------
    # Loop 2: D[i][l] = D[i][l]*beta + sum_j tmp[i][j] * C[j][l]
    # ---------------------------------------------------------------
    xorq %r8, %r8          # i = 0
.L2_i:
    cmp %r12, %r8
    jge .L2_end
    xorq %rcx, %rcx        # l = 0
.L2_l:
    cmp %r15, %rcx
    jge .L2_l_end

    mov %r8, %rax
    imul %r15, %rax        # rax = i*nl
    add %rcx, %rax         # rax = i*nl + l
    movsd (%r11,%rax,8), %xmm2    # D[i][l]
    mulsd %xmm1, %xmm2            # D[i][l]*beta
    movaps %xmm2, %xmm6
    pxor %xmm5, %xmm5             # sum = 0

    xorq %rdx, %rdx        # j = 0
.L2_j:
    cmp %r13, %rdx
    jge .L2_j_end

    mov %r8, %rax
    imul %r13, %rax        # rax = i*nj
    add %rdx, %rax         # rax = i*nj + j
    movsd (%rbx,%rax,8), %xmm3    # tmp[i][j]

    mov %rdx, %rsi
    imul %r15, %rsi        # rsi = j*nl
    add %rcx, %rsi         # rsi = j*nl + l
    movsd (%r10,%rsi,8), %xmm4    # C[j][l]

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm5

    inc %rdx
    jmp .L2_j
.L2_j_end:
    addsd %xmm5, %xmm6     # beta*D[i][l] + sum

    mov %r8, %rax
    imul %r15, %rax        # rax = i*nl
    add %rcx, %rax         # rax = i*nl + l
    movsd %xmm6, (%r11,%rax,8)    # store D[i][l]

    inc %rcx
    jmp .L2_l
.L2_l_end:
    inc %r8
    jmp .L2_i
.L2_end:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size mm2, .-mm2
