# void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)

    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp

    # Save all arguments to local stack variables
    # Original args:
    #   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    #   [old_rsp+8]  = A
    #   [old_rsp+16] = B
    #   [old_rsp+24] = F
    #   [old_rsp+32] = C
    #   [old_rsp+40] = D
    #   [old_rsp+48] = G
    #
    # After pushq %rbp and movq %rsp, %rbp:
    #   [rbp+8]  = return address
    #   [rbp+16] = A
    #   [rbp+24] = B
    #   [rbp+32] = F
    #   [rbp+40] = C
    #   [rbp+48] = D
    #   [rbp+56] = G

    # Store all args to local variables (we'll use the 32 bytes we allocated)
    # Actually, we can just access them directly via rbp offsets for the stack args,
    # and save the register args to local slots.

    # Let me save register args to local slots:
    movq    %rdi, -8(%rbp)      # ni
    movq    %rsi, -16(%rbp)     # nj
    movq    %rdx, -24(%rbp)     # nk
    # nl, nm, E are in rcx, r8, r9 - save them too
    pushq   %rcx
    pushq   %r8
    pushq   %r9
    # Now stack: [rbp-32] = nl, [rbp-40] = nm, [rbp-48] = E

    # Pointers:
    # A = [rbp+16], B = [rbp+24], F = [rbp+32], C = [rbp+40], D = [rbp+48], G = [rbp+56]
    # E = [rbp-48]

    # ===== Phase 1: E = A * B (ni x nj) =====
    # A: ni x nk, B: nk x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]

    # Load sizes
    movq    -8(%rbp), %r15      # ni
    movq    -16(%rbp), %r14     # nj
    movq    -24(%rbp), %r13     # nk
    movq    -48(%rbp), %r11     # E
    movq    16(%rbp), %r10      # A
    movq    24(%rbp), %r12      # B

    xorq    %rax, %rax          # i = 0
    .Lphase1_i:
    cmpq    %r15, %rax
    jge     .Lphase1_end
    xorq    %rcx, %rcx          # j = 0
    .Lphase1_j:
    cmpq    %r14, %rcx
    jge     .Lphase1_next_i

    # Compute E[i][j]
    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx          # k = 0
    .Lphase1_k:
    cmpq    %r13, %rdx
    jge     .Lphase1_k_done

    # A[i][k]: index = i*nk + k
    movq    %rax, %r8
    imulq   %r13, %r8
    addq    %rdx, %r8
    movsd   (%r10, %r8, 8), %xmm1

    # B[k][j]: index = k*nj + j
    movq    %rdx, %r9
    imulq   %r14, %r9
    addq    %rcx, %r9
    movsd   (%r12, %r9, 8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lphase1_k

    .Lphase1_k_done:
    # Store to E[i][j]: index = i*nj + j
    movq    %rax, %r8
    imulq   %r14, %r8
    addq    %rcx, %r8
    movsd   %xmm0, (%r11, %r8, 8)

    incq    %rcx
    jmp     .Lphase1_j

    .Lphase1_next_i:
    incq    %rax
    jmp     .Lphase1_i

    .Lphase1_end:

    # ===== Phase 2: F = C * D (nj x nl) =====
    # C: nj x nm, D: nm x nl
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]

    movq    -16(%rbp), %r14     # nj (row dim of F)
    movq    -40(%rbp), %r13     # nm (inner dim)
    movq    -32(%rbp), %r15     # nl (col dim of F)
    movq    32(%rbp), %r11      # F
    movq    40(%rbp), %r10      # C
    movq    48(%rbp), %r12      # D

    xorq    %rax, %rax          # i = 0
    .Lphase2_i:
    cmpq    %r14, %rax
    jge     .Lphase2_end
    xorq    %rcx, %rcx          # j = 0
    .Lphase2_j:
    cmpq    %r15, %rcx
    jge     .Lphase2_next_i

    # Compute F[i][j]
    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx          # k = 0
    .Lphase2_k:
    cmpq    %r13, %rdx
    jge     .Lphase2_k_done

    # C[i][k]: index = i*nm + k
    movq    %rax, %r8
    imulq   %r13, %r8
    addq    %rdx, %r8
    movsd   (%r10, %r8, 8), %xmm1

    # D[k][j]: index = k*nl + j
    movq    %rdx, %r9
    imulq   %r15, %r9
    addq    %rcx, %r9
    movsd   (%r12, %r9, 8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lphase2_k

    .Lphase2_k_done:
    # Store to F[i][j]: index = i*nl + j
    movq    %rax, %r8
    imulq   %r15, %r8
    addq    %rcx, %r8
    movsd   %xmm0, (%r11, %r8, 8)

    incq    %rcx
    jmp     .Lphase2_j

    .Lphase2_next_i:
    incq    %rax
    jmp     .Lphase2_i

    .Lphase2_end:

    # ===== Phase 3: G = E * F (ni x nl) =====
    # E: ni x nj, F: nj x nl
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]

    movq    -8(%rbp), %r15      # ni
    movq    -32(%rbp), %r13     # nl (col dim of G)
    movq    -16(%rbp), %r14     # nj (inner dim)
    movq    56(%rbp), %r11      # G
    movq    -48(%rbp), %r10     # E
    movq    32(%rbp), %r12      # F

    xorq    %rax, %rax          # i = 0
    .Lphase3_i:
    cmpq    %r15, %rax
    jge     .Lphase3_end
    xorq    %rcx, %rcx          # j = 0
    .Lphase3_j:
    cmpq    %r13, %rcx
    jge     .Lphase3_next_i

    # Compute G[i][j]
    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx          # k = 0
    .Lphase3_k:
    cmpq    %r14, %rdx
    jge     .Lphase3_k_done

    # E[i][k]: index = i*nj + k
    movq    %rax, %r8
    imulq   %r14, %r8
    addq    %rdx, %r8
    movsd   (%r10, %r8, 8), %xmm1

    # F[k][j]: index = k*nl + j
    movq    %rdx, %r9
    imulq   %r13, %r9
    addq    %rcx, %r9
    movsd   (%r12, %r9, 8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lphase3_k

    .Lphase3_k_done:
    # Store to G[i][j]: index = i*nl + j
    movq    %rax, %r8
    imulq   %r13, %r8
    addq    %rcx, %r8
    movsd   %xmm0, (%r11, %r8, 8)

    incq    %rcx
    jmp     .Lphase3_j

    .Lphase3_next_i:
    incq    %rax
    jmp     .Lphase3_i

    .Lphase3_end:

    # Restore stack
    addq    $48, %rsp           # pop rcx, r8, r9 that we pushed
    addq    $32, %rsp
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
