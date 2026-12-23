.text
.globl mm3

# mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
# G = (A*B) * (C*D)

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    subq    $32, %rsp    # space for saved values

    # Stack layout (from rbp):
    # rbp+8:   A
    # rbp+16:  B
    # rbp+24:  F
    # rbp+32:  C
    # rbp+40:  D
    # rbp+48:  G
    # rbp-8:   (padding)
    # rbp-16:  saved nk
    # rbp-24:  saved nl (but nl is in r15, so maybe not needed)
    
    # Let me just use dedicated registers for everything:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl, rbx = nm
    # r10 = E, r11 = A, rcx = B, rdx = F, rsi = C, rdi = D, rax = G
    # Loop: r8 = i, r9 = j, r14 = k (r14=nk, conflict!)
    
    # I'll use r14 for k and save nk to rbp-8.
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx
    movq    %r9,  %r10
    movq    (%rbp, 8),  %r11
    movq    (%rbp, 16), %rcx
    movq    (%rbp, 24), %rdx
    movq    (%rbp, 32), %rsi
    movq    (%rbp, 40), %rdi
    movq    (%rbp, 48), %rax
    movq    %r14, -8(%rbp)  # save nk
    
    # Now r14 is free for k loop
    
    # Step 1: E = A * B
    xorq    %r8, %r8
.L1_i:
    cmpq    %r12, %r8
    jge     .L1_done
    xorq    %r9, %r9
.L1_j:
    cmpq    %r13, %r9
    jge     .L1_next_i
    xorpd   %xmm0, %xmm0
    xorq    %r14, %r14
.L1_k:
    cmpq    -8(%rbp), %r14
    jge     .L1_k_done
    # A[i][k]
    movq    %r8, %rdx
    imulq   -8(%rbp), %rdx
    addq    %r14, %rdx
    shlq    $3, %rdx
    movsd   (%r11, %rdx, 1), %xmm1
    # B[k][j]
    movq    %r14, %rdx
    imulq   %r13, %rdx
    addq    %r9, %rdx
    shlq    $3, %rdx
    movsd   (%rcx, %rdx, 1), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r14
    jmp     .L1_k
.L1_k_done:
    movq    %r8, %rdx
    imulq   %r13, %rdx
    addq    %r9, %rdx
    shlq    $3, %rdx
    movsd   %xmm0, (%r10, %rdx, 1)
    incq    %r9
    jmp     .L1_j
.L1_next_i:
    incq    %r8
    jmp     .L1_i
.L1_done:

    # Step 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    xorq    %r8, %r8
.L2_i:
    cmpq    %r13, %r8
    jge     .L2_done
    xorq    %r9, %r9
.L2_j:
    cmpq    %r15, %r9
    jge     .L2_next_i
    xorpd   %xmm0, %xmm0
    xorq    %r14, %r14
.L2_k:
    cmpq    %rbx, %r14
    jge     .L2_k_done
    # C[i][k]
    movq    %r8, %rdx
    imulq   %rbx, %rdx
    addq    %r14, %rdx
    shlq    $3, %rdx
    movsd   (%rsi, %rdx, 1), %xmm1
    # D[k][j]
    movq    %r14, %rdx
    imulq   %r15, %rdx
    addq    %r9, %rdx
    shlq    $3, %rdx
    movsd   (%rdi, %rdx, 1), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r14
    jmp     .L2_k
.L2_k_done:
    movq    %r8, %rdx
    imulq   %r15, %rdx
    addq    %r9, %rdx
    shlq    $3, %rdx
    movsd   %xmm0, (%rdx, %rdx, 1)  # F ptr is in rdx but I clobbered it!
    # F is in rdx. I used rdx as temp. Let me reload.
    movq    (%rbp, 24), %rdx
    movq    %r8, %r14
    imulq   %r15, %r14
    addq    %r9, %r14
    shlq    $3, %r14
    movsd   %xmm0, (%rdx, %r14, 1)
    incq    %r9
    jmp     .L2_j
.L2_next_i:
    incq    %r8
    jmp     .L2_i
.L2_done:

    # Step 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    xorq    %r8, %r8
.L3_i:
    cmpq    %r12, %r8
    jge     .L3_done
    xorq    %r9, %r9
.L3_j:
    cmpq    %r15, %r9
    jge     .L3_next_i
    xorpd   %xmm0, %xmm0
    xorq    %r14, %r14
.L3_k:
    cmpq    %r13, %r14
    jge     .L3_k_done
    # E[i][k]
    movq    %r8, %rdx
    imulq   %r13, %rdx
    addq    %r14, %rdx
    shlq    $3, %rdx
    movsd   (%r10, %rdx, 1), %xmm1
    # F[k][j]
    movq    %r14, %rdx
    imulq   %r15, %rdx
    addq    %r9, %rdx
    shlq    $3, %rdx
    movq    (%rbp, 24), %r11   # F ptr (r11 was A, not needed now)
    movsd   (%r11, %rdx, 1), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r14
    jmp     .L3_k
.L3_k_done:
    movq    %r8, %rdx
    imulq   %r15, %rdx
    addq    %r9, %rdx
    shlq    $3, %rdx
    movsd   %xmm0, (%rax, %rdx, 1)   # G in rax
    incq    %r9
    jmp     .L3_j
.L3_next_i:
    incq    %r8
    jmp     .L3_i
.L3_done:

    addq    $32, %rsp
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
