    .text
    .globl mm3
mm3:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # local slot for nm
    movq    %r8, (%rsp)             # store nm

    # Save dimensions in callee-saved registers
    movq    %rdi, %r12              # ni
    movq    %rsi, %r13              # nj
    movq    %rdx, %r14              # nk
    movq    %rcx, %r15              # nl
    movq    %r9,  %r11              # E

    # Zero out E (ni*nj doubles)
    movq    %r12, %rax
    imulq   %r13, %rax
    movq    %rax, %rcx
    xorl    %eax, %eax
    movq    %r11, %rdi
    rep stosq

    # Zero out F (nj*nl doubles)
    movq    %r13, %rax
    imulq   %r15, %rax
    movq    %rax, %rcx
    xorl    %eax, %eax
    movq    32(%rbp), %rdi          # F
    rep stosq

    # ============ Compute E = A * B ============
    movq    16(%rbp), %r8           # A
    movq    24(%rbp), %r9           # B
    # E base in %r11
    xorl    %esi, %esi              # i = 0
.L_AB_i:
    cmpq    %r12, %rsi
    jge     .L_AB_i_end

    # rdx = E + i*nj
    movq    %rsi, %rax
    imulq   %r13, %rax
    leaq    (%r11,%rax,8), %rdx

    xorl    %edi, %edi              # j = 0
.L_AB_j:
    cmpq    %r13, %rdi
    jge     .L_AB_j_end

    # rcx = A + i*nk
    movq    %rsi, %rax
    imulq   %r14, %rax
    leaq    (%r8, %rax, 8), %rcx

    # r10 = end pointer = rcx + nk*8
    leaq    (%rcx, %r14, 8), %r10

    # rax = B + j
    leaq    (%r9, %rdi, 8), %rax

    # sum = 0
    xorpd   %xmm0, %xmm0
.L_AB_k:
    cmpq    %r10, %rcx
    jae     .L_AB_k_end
    movsd   (%rcx), %xmm1           # A[i*nk+k]
    movsd   (%rax), %xmm2           # B[k*nj+j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rcx                # next A
    leaq    (%rax, %r13, 8), %rax   # B += nj*8
    jmp     .L_AB_k
.L_AB_k_end:
    # E[i*nj+j] = sum
    leaq    (%rdx, %rdi, 8), %r10
    movsd   %xmm0, (%r10)
    incq    %rdi
    jmp     .L_AB_j
.L_AB_j_end:
    incq    %rsi
    jmp     .L_AB_i
.L_AB_i_end:

    # ============ Compute F = C * D ============
    movq    40(%rbp), %r8           # C
    movq    48(%rbp), %r9           # D
    movq    32(%rbp), %r10          # F
    # load nm from local slot
    movq    (%rsp), %r14            # nm

    xorl    %esi, %esi              # i = 0
.L_CD_i:
    cmpq    %r13, %rsi              # i < nj
    jge     .L_CD_i_end

    # rdx = F + i*nl
    movq    %rsi, %rax
    imulq   %r15, %rax
    leaq    (%r10, %rax, 8), %rdx

    xorl    %edi, %edi              # j = 0
.L_CD_j:
    cmpq    %r15, %rdi              # j < nl
    jge     .L_CD_j_end

    # rcx = C + i*nm
    movq    %rsi, %rax
    imulq   %r14, %rax
    leaq    (%r8, %rax, 8), %rcx

    # r11 = end pointer = rcx + nm*8
    leaq    (%rcx, %r14, 8), %r11

    # rax = D + j
    leaq    (%r9, %rdi, 8), %rax

    # sum = 0
    xorpd   %xmm0, %xmm0
.L_CD_k:
    cmpq    %r11, %rcx
    jae     .L_CD_k_end
    movsd   (%rcx), %xmm1           # C[i*nm+k]
    movsd   (%rax), %xmm2           # D[k*nl+j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rcx
    leaq    (%rax, %r15, 8), %rax   # D += nl*8
    jmp     .L_CD_k
.L_CD_k_end:
    # F[i*nl+j] = sum
    leaq    (%rdx, %rdi, 8), %r11
    movsd   %xmm0, (%r11)
    incq    %rdi
    jmp     .L_CD_j
.L_CD_j_end:
    incq    %rsi
    jmp     .L_CD_i
.L_CD_i_end:

    # ============ Compute G = E * F ============
    movq    32(%rbp), %r8           # F
    movq    56(%rbp), %r9           # G
    # E base in %r11
    # nj in %r13, nl in %r15, ni in %r12

    xorl    %esi, %esi              # i = 0
.L_EF_i:
    cmpq    %r12, %rsi
    jge     .L_EF_i_end

    # rdx = G + i*nl
    movq    %rsi, %rax
    imulq   %r15, %rax
    leaq    (%r9, %rax, 8), %rdx

    # rcx = E + i*nj
    movq    %rsi, %rax
    imulq   %r13, %rax
    leaq    (%r11, %rax, 8), %rcx

    xorl    %edi, %edi              # j = 0
.L_EF_j:
    cmpq    %r15, %rdi
    jge     .L_EF_j_end

    # r10 = end pointer = rcx + nj*8
    leaq    (%rcx, %r13, 8), %r10

    # rax = F + j
    leaq    (%r8, %rdi, 8), %rax

    # sum = 0
    xorpd   %xmm0, %xmm0
.L_EF_k:
    cmpq    %r10, %rcx
    jae     .L_EF_k_end
    movsd   (%rcx), %xmm1           # E[i*nj+k]
    movsd   (%rax), %xmm2           # F[k*nl+j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rcx
    leaq    (%rax, %r15, 8), %rax   # F += nl*8
    jmp     .L_EF_k
.L_EF_k_end:
    # G[i*nl+j] = sum
    leaq    (%rdx, %rdi, 8), %r10
    movsd   %xmm0, (%r10)
    incq    %rdi
    jmp     .L_EF_j
.L_EF_j_end:
    incq    %rsi
    jmp     .L_EF_i
.L_EF_i_end:

    # Epilogue
    addq    $8, %rsp                # free local slot
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
