    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Integer/pointer args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # Stack args (at entry, before our prologue): [rsp+8]=B, [rsp+16]=C, [rsp+24]=D
    # Float args: xmm0=alpha, xmm1=beta

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp        # local slot to save nl (rcx)

    # After 6 pushes (48 bytes) + sub 8 = 56 bytes, original stack args:
    # B at current_rsp+64, C at +72, D at +80
    movq    64(%rsp), %r12  # B
    movq    72(%rsp), %r13  # C
    movq    80(%rsp), %r14  # D

    movsd   %xmm0, %xmm8    # alpha kept here
    movsd   %xmm1, %xmm9    # beta kept here

    movq    %rcx, 0(%rsp)   # save nl, free rcx as scratch during pass 1

    # -------- Pass 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] --------
    xor     %r15, %r15      # i = 0
L1_i:
    cmp     %rdi, %r15
    jge     L1_i_end

    movq    %r15, %rax
    imulq   %rdx, %rax
    leaq    (%r9,%rax,8), %r11   # r11 = &A[i][0]

    movq    %r15, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r10   # r10 = &tmp[i][0]

    xor     %rbx, %rbx      # j = 0
L1_j:
    cmp     %rsi, %rbx
    jge     L1_j_end

    xorpd   %xmm0, %xmm0
    leaq    (%r12,%rbx,8), %rcx  # rcx = &B[0][j]
    movq    %r11, %rax           # rax = &A[i][0]
    xor     %rbp, %rbp      # k = 0
L1_k:
    cmp     %rdx, %rbp
    jge     L1_k_end

    movsd   (%rax), %xmm1
    movsd   (%rcx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $8, %rax
    leaq    (%rcx,%rsi,8), %rcx  # advance by nj*8 (next row of B)
    incq    %rbp
    jmp     L1_k
L1_k_end:
    mulsd   %xmm8, %xmm0
    movsd   %xmm0, (%r10,%rbx,8) # tmp[i][j]

    incq    %rbx
    jmp     L1_j
L1_j_end:
    incq    %r15
    jmp     L1_i
L1_i_end:

    movq    0(%rsp), %rcx   # reload nl

    # -------- Pass 2: D[i][l] = beta*D[i][l] + sum_k tmp[i][k]*C[k][l] --------
    xor     %r15, %r15      # i = 0
L2_i:
    cmp     %rdi, %r15
    jge     L2_i_end

    movq    %r15, %rax
    imulq   %rsi, %rax
    leaq    (%r8,%rax,8), %r11   # r11 = &tmp[i][0]

    movq    %r15, %rax
    imulq   %rcx, %rax
    leaq    (%r14,%rax,8), %r10  # r10 = &D[i][0]

    xor     %rbx, %rbx      # l = 0
L2_l:
    cmp     %rcx, %rbx
    jge     L2_l_end

    xorpd   %xmm0, %xmm0
    movq    %r11, %rax           # rax = &tmp[i][0]
    leaq    (%r13,%rbx,8), %r9   # r9 = &C[0][l]
    xor     %rbp, %rbp      # k = 0
L2_k:
    cmp     %rsi, %rbp
    jge     L2_k_end

    movsd   (%rax), %xmm1
    movsd   (%r9), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $8, %rax
    leaq    (%r9,%rcx,8), %r9    # advance by nl*8 (next row of C)
    incq    %rbp
    jmp     L2_k
L2_k_end:
    movsd   (%r10,%rbx,8), %xmm1
    mulsd   %xmm9, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rbx,8) # D[i][l]

    incq    %rbx
    jmp     L2_l
L2_l_end:
    incq    %r15
    jmp     L2_i
L2_i_end:

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   mm2, .-mm2
