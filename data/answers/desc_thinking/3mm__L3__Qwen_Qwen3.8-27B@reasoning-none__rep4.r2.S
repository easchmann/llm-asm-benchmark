# void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)

    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp

    # Save caller-saved registers (rbx, r12-r15) and set up stack
    # Arguments (System V):
    #   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    #   [rsp+8]  = A (after push rbp, so [rbp+8] = return addr, [rbp+16] = A)
    #   Actually after push rbp; mov rbp, rsp:
    #   [rbp] = old rbp
    #   [rbp+8] = return address
    #   [rbp+16] = A
    #   [rbp+24] = B
    #   [rbp+32] = F
    #   [rbp+40] = C
    #   [rbp+48] = D
    #   [rbp+56] = G

    # Save all arguments to local variables
    movq    %rdi, -8(%rbp)      # ni
    movq    %rsi, -16(%rbp)     # nj
    movq    %rdx, -24(%rbp)     # nk
    movq    %rcx, -32(%rbp)     # nl
    movq    %r8,  -40(%rbp)     # nm
    movq    %r9,  -48(%rbp)     # E

    # Load stack args into local variables
    movq    16(%rbp), %rax
    movq    %rax, -56(%rbp)     # A
    movq    24(%rbp), %rax
    movq    %rax, -48(%rbp)     # wait, -48 is E, need different slots

    # Let me redo this more carefully with proper local slots
    # I'll use -8, -16, -24, -32, -40, -48, -56, -64, -72, -80, -88, -96
    # but I only allocated 64. Let me allocate more.

    # Redo: allocate enough space
    # Actually let me just use a cleaner approach

    # Restore stack and redo
    addq    $64, %rsp
    popq    %rbp
    ret

# Let me rewrite the whole thing properly

    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $96, %rsp

    # Save all 12 arguments to local slots
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # stack: A, B, F, C, D, G at [rbp+16], [rbp+24], [rbp+32], [rbp+40], [rbp+48], [rbp+56]

    movq    %rdi, -8(%rbp)      # ni
    movq    %rsi, -16(%rbp)     # nj
    movq    %rdx, -24(%rbp)     # nk
    movq    %rcx, -32(%rbp)     # nl
    movq    %r8,  -40(%rbp)     # nm
    movq    %r9,  -48(%rbp)     # E

    movq    16(%rbp), -56(%rbp) # A
    movq    24(%rbp), -64(%rbp) # B
    movq    32(%rbp), -72(%rbp) # F
    movq    40(%rbp), -80(%rbp) # C
    movq    48(%rbp), -88(%rbp) # D
    movq    56(%rbp), -96(%rbp) # G

    # ===== Phase 1: E = A * B (ni x nj) =====
    # A: ni x nk, B: nk x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]

    movq    -8(%rbp), %r15      # ni
    movq    -16(%rbp), %r14     # nj
    movq    -24(%rbp), %r13     # nk
    movq    -48(%rbp), %r11     # E
    movq    -56(%rbp), %r10     # A
    movq    -64(%rbp), %r12     # B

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
    movq    -72(%rbp), %r11     # F
    movq    -80(%rbp), %r10     # C
    movq    -88(%rbp), %r12     # D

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
    movq    -96(%rbp), %r11     # G
    movq    -48(%rbp), %r10     # E
    movq    -72(%rbp), %r12     # F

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
    addq    $96, %rsp
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
