.text
.globl mm3
mm3:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp            # align stack

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9 = E, stack: A, B, F, C, D, G
    # At this point: 8(%rbp) = A, 16(%rbp) = B, 24(%rbp) = F, 32(%rbp) = C, 40(%rbp) = D, 48(%rbp) = G

    movq    %rdi, %r14          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r12          # nk
    movq    %rcx, %r11          # nl
    movq    %r8, %r10           # nm

    # We will use:
    # r15 = pointer to E
    # rbx = pointer to F
    # r9  = pointer to G

    movq    %r9, %r15           # E
    movq    24(%rbp), %rbx      # F
    movq    48(%rbp), %r9       # G

    # -------------------------------------------
    # Compute E = A * B (ni x nj)
    # -------------------------------------------
    movq    %r14, %rax          # i = 0
.L_loop_i:
    testq   %rax, %rax
    jle     .L_end_loop_i
    movq    %r13, %rbp_tmp      # j loop counter
.L_loop_j:
    decq    %rbp_tmp
    js      .L_next_i
    # compute index (i*nj + j) in rcx
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %rbp_tmp, %rcx
    # pointer to E[i*nj + j]
    leaq    (%r15,%rcx,8), %rsi

    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)       # E[i][j] = 0.0

    # inner k loop
    xorq    %rdx, %rdx          # k = 0
.L_loop_k1:
    cmpq    %r12, %rdx
    jge     .L_end_k1

    # A[i * nk + k] index
    movq    %rax, %rsi
    imulq   %r12, %rsi
    addq    %rdx, %rsi
    # pointer to A[..]
    movq    8(%rbp), %rdi
    movsd   (%rdi,%rsi,8), %xmm1

    # B[k * nj + j] index
    movq    %rdx, %rsi
    imulq   %r13, %rsi
    addq    %rbp_tmp, %rsi
    movq    16(%rbp), %rdi
    movsd   (%rdi,%rsi,8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rdx
    jmp     .L_loop_k1
.L_end_k1:
    vmovsd  %xmm0, (%r15,%rcx,8)   # store result E[i][j]

    jmp     .L_loop_j
.L_next_i:
    incq    %rax
    cmpq    %r14, %rax
    jl      .L_loop_i
.L_end_loop_i:
    # Done with E

    # -------------------------------------------
    # Compute F = C * D (nj x nl)
    # -------------------------------------------
    movq    %r13, %rax          # i = 0 (nj rows)
.L_loop_i2:
    testq   %rax, %rax
    jle     .L_end_loop_i2
    movq    %r11, %rbp_tmp      # j = nl
.L_loop_j2:
    decq    %rbp_tmp
    js      .L_next_i2
    # index F[i * nl + j]
    movq    %rax, %rcx
    imulq   %r11, %rcx
    addq    %rbp_tmp, %rcx
    leaq    (%rbx,%rcx,8), %rsi

    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    xorq    %rdx, %rdx          # k = 0
.L_loop_k2:
    cmpq    %r10, %rdx
    jge     .L_end_k2

    # C[i * nm + k]
    movq    %rax, %rsi
    imulq   %r10, %rsi
    addq    %rdx, %rsi
    movq    32(%rbp), %rdi
    movsd   (%rdi,%rsi,8), %xmm1

    # D[k * nl + j]
    movq    %rdx, %rsi
    imulq   %r11, %rsi
    addq    %rbp_tmp, %rsi
    movq    40(%rbp), %rdi
    movsd   (%rdi,%rsi,8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rdx
    jmp     .L_loop_k2
.L_end_k2:
    vmovsd  %xmm0, (%rbx,%rcx,8)

    jmp     .L_loop_j2
.L_next_i2:
    incq    %rax
    cmpq    %r13, %rax
    jl      .L_loop_i2
.L_end_loop_i2:
    # Done with F

    # -------------------------------------------
    # Compute G = E * F (ni x nl)
    # -------------------------------------------
    movq    %r14, %rax          # i
.L_loop_i3:
    testq   %rax, %rax
    jle     .L_end_loop_i3
    movq    %r11, %rbp_tmp      # j
.L_loop_j3:
    decq    %rbp_tmp
    js      .L_next_i3
    # G[i * nl + j]
    movq    %rax, %rcx
    imulq   %r11, %rcx
    addq    %rbp_tmp, %rcx
    leaq    (%r9,%rcx,8), %rsi

    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)

    xorq    %rdx, %rdx          # k
.L_loop_k3:
    cmpq    %r13, %rdx
    jge     .L_end_k3

    # E[i * nj + k]
    movq    %rax, %rsi
    imulq   %r13, %rsi
    addq    %rdx, %rsi
    movsd   (%r15,%rsi,8), %xmm1

    # F[k * nl + j]
    movq    %rdx, %rsi
    imulq   %r11, %rsi
    addq    %rbp_tmp, %rsi
    movsd   (%rbx,%rsi,8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rdx
    jmp     .L_loop_k3
.L_end_k3:
    vmovsd  %xmm0, (%r9,%rcx,8)

    jmp     .L_loop_j3
.L_next_i3:
    incq    %rax
    cmpq    %r14, %rax
    jl      .L_loop_i3
.L_end_loop_i3:

    pop     %rbx
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    pop     %rbp
    ret

.section .note.GNU-stack,"",@progbits
