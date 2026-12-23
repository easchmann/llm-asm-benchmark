.text
.globl mm3
.type mm3, @function

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $80, %rsp

    # Save all arguments to stack locals
    # At this point, rsp has been adjusted by 8 pushes (64 bytes) + 80 = 144 bytes from original rsp
    # Original rsp + 8 (A) = current rsp + 152
    # Original rsp + 16 (B) = current rsp + 160
    # Original rsp + 24 (F) = current rsp + 168
    # Original rsp + 32 (C) = current rsp + 176
    # Original rsp + 40 (D) = current rsp + 184
    # Original rsp + 48 (G) = current rsp + 192
    
    # Local variable layout in my 80-byte area:
    # -80(%rsp): ni
    # -72(%rsp): nj
    # -64(%rsp): nk
    # -56(%rsp): nl
    # -48(%rsp): nm
    # -40(%rsp): E
    # -32(%rsp): A
    # -24(%rsp): B
    # -16(%rsp): F
    # -8(%rsp):  C
    # +0(%rsp):  D
    # +8(%rsp):  G

    movq    %rdi, -80(%rsp)       # ni
    movq    %rsi, -72(%rsp)       # nj
    movq    %rdx, -64(%rsp)       # nk
    movq    %rcx, -56(%rsp)       # nl
    movq    %r8,  -48(%rsp)       # nm
    movq    %r9,  -40(%rsp)       # E
    movq    152(%rsp), -32(%rsp)  # A
    movq    160(%rsp), -24(%rsp)  # B
    movq    168(%rsp), -16(%rsp)  # F
    movq    176(%rsp), -8(%rsp)   # C
    movq    184(%rsp), 0(%rsp)    # D
    movq    192(%rsp), 8(%rsp)    # G

    # Phase 1: E = A * B
    # E is ni x nj, A is ni x nk, B is nk x nj
    xorq    %rax, %rax            # i = 0

.phase1_i_loop:
    cmpq    -80(%rsp), %rax
    jae     .phase2

    # Load E base
    movq    -40(%rsp), %r10       # E
    movq    -72(%rsp), %rbx       # nj
    movq    -64(%rsp), %r12       # nk
    movq    -32(%rsp), %r13       # A
    movq    -24(%rsp), %r14       # B

    xorq    %rcx, %rcx            # j = 0

.phase1_j_loop:
    cmpq    %rbx, %rcx
    jae     .phase1_i_next

    # Compute index for E[i*nj + j]
    movq    %rax, %r15
    imulq   %rbx, %r15            # r15 = i * nj
    addq    %rcx, %r15            # r15 = i*nj + j

    # Initialize E[i*nj + j] = 0.0
    movsd   %xmm0, 0(%r10, %r15, 8)

    # Inner loop over k
    xorq    %rdx, %rdx            # k = 0

.phase1_k_loop:
    cmpq    %r12, %rdx
    jae     .phase1_k_done

    # Load A[i*nk + k]
    movq    %rax, %r11
    imulq   %r12, %r11            # r11 = i * nk
    addq    %rdx, %r11            # r11 = i*nk + k
    movsd   0(%r13, %r11, 8), %xmm0

    # Load B[k*nj + j]
    movq    %rdx, %r11
    imulq   %rbx, %r11            # r11 = k * nj
    addq    %rcx, %r11            # r11 = k*nj + j
    movsd   0(%r14, %r11, 8), %xmm1

    # Multiply and accumulate
    mulsd   %xmm1, %xmm0
    movsd   0(%r10, %r15, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%r10, %r15, 8)

    incq    %rdx
    jmp     .phase1_k_loop

.phase1_k_done:
    incq    %rcx
    jmp     .phase1_j_loop

.phase1_i_next:
    incq    %rax
    jmp     .phase1_i_loop

# Phase 2: F = C * D
# F is nj x nl, C is nj x nm, D is nm x nl
    xorq    %rax, %rax            # i = 0

.phase2_i_loop:
    cmpq    -72(%rsp), %rax
    jae     .phase3

    # Load F base
    movq    -16(%rsp), %r10       # F
    movq    -56(%rsp), %rbx       # nl
    movq    -48(%rsp), %r12       # nm
    movq    -8(%rsp), %r13        # C
    movq    0(%rsp), %r14         # D

    xorq    %rcx, %rcx            # j = 0

.phase2_j_loop:
    cmpq    %rbx, %rcx
    jae     .phase2_i_next

    # Compute index for F[i*nl + j]
    movq    %rax, %r15
    imulq   %rbx, %r15            # r15 = i * nl
    addq    %rcx, %r15            # r15 = i*nl + j

    # Initialize F[i*nl + j] = 0.0
    movsd   %xmm0, 0(%r10, %r15, 8)

    # Inner loop over k
    xorq    %rdx, %rdx            # k = 0

.phase2_k_loop:
    cmpq    %r12, %rdx
    jae     .phase2_k_done

    # Load C[i*nm + k]
    movq    %rax, %r11
    imulq   %r12, %r11            # r11 = i * nm
    addq    %rdx, %r11            # r11 = i*nm + k
    movsd   0(%r13, %r11, 8), %xmm0

    # Load D[k*nl + j]
    movq    %rdx, %r11
    imulq   %rbx, %r11            # r11 = k * nl
    addq    %rcx, %r11            # r11 = k*nl + j
    movsd   0(%r14, %r11, 8), %xmm1

    # Multiply and accumulate
    mulsd   %xmm1, %xmm0
    movsd   0(%r10, %r15, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%r10, %r15, 8)

    incq    %rdx
    jmp     .phase2_k_loop

.phase2_k_done:
    incq    %rcx
    jmp     .phase2_j_loop

.phase2_i_next:
    incq    %rax
    jmp     .phase2_i_loop

# Phase 3: G = E * F
# G is ni x nl, E is ni x nj, F is nj x nl
    xorq    %rax, %rax            # i = 0

.phase3_i_loop:
    cmpq    -80(%rsp), %rax
    jae     .done

    # Load G base
    movq    8(%rsp), %r10         # G
    movq    -56(%rsp), %rbx       # nl
    movq    -72(%rsp), %r12       # nj
    movq    -40(%rsp), %r13       # E
    movq    -16(%rsp), %r14       # F

    xorq    %rcx, %rcx            # j = 0

.phase3_j_loop:
    cmpq    %rbx, %rcx
    jae     .phase3_i_next

    # Compute index for G[i*nl + j]
    movq    %rax, %r15
    imulq   %rbx, %r15            # r15 = i * nl
    addq    %rcx, %r15            # r15 = i*nl + j

    # Initialize G[i*nl + j] = 0.0
    movsd   %xmm0, 0(%r10, %r15, 8)

    # Inner loop over k (up to nj)
    xorq    %rdx, %rdx            # k = 0

.phase3_k_loop:
    cmpq    %r12, %rdx
    jae     .phase3_k_done

    # Load E[i*nj + k]
    movq    %rax, %r11
    imulq   %r12, %r11            # r11 = i * nj
    addq    %rdx, %r11            # r11 = i*nj + k
    movsd   0(%r13, %r11, 8), %xmm0

    # Load F[k*nl + j]
    movq    %rdx, %r11
    imulq   %rbx, %r11            # r11 = k * nl
    addq    %rcx, %r11            # r11 = k*nl + j
    movsd   0(%r14, %r11, 8), %xmm1

    # Multiply and accumulate
    mulsd   %xmm1, %xmm0
    movsd   0(%r10, %r15, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 0(%r10, %r15, 8)

    incq    %rdx
    jmp     .phase3_k_loop

.phase3_k_done:
    incq    %rcx
    jmp     .phase3_j_loop

.phase3_i_next:
    incq    %rax
    jmp     .phase3_i_loop

.done:
    addq    $80, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
