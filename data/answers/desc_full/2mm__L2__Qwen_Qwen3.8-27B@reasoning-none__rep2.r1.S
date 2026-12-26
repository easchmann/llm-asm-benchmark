    .text
    .globl mm2
    .p2align 4
    .type mm2, @function

mm2:
    # System V x86-64 calling convention:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # r8 = alpha, r9 = beta
    # [rsp+8] = tmp, [rsp+16] = A, [rsp+24] = B, [rsp+32] = C, [rsp+40] = D

    # Save callee-saved registers
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbp
    pushq   %rbx
    pushq   %rax

    # Local space for XMM registers
    subq    $256, %rsp

    # At entry, original RSP pointed to: [tmp, A, B, C, D]
    # After 7 pushes (56 bytes) + 256 bytes = 312 bytes from original RSP
    # So:
    # tmp = RSP + 312
    # A   = RSP + 320
    # B   = RSP + 328
    # C   = RSP + 336
    # D   = RSP + 344

    # Load alpha and beta
    movsd   (%r8), %xmm15    # xmm15 = alpha
    movsd   (%r9), %xmm14    # xmm14 = beta
    movapd  %xmm15, %xmm13   # xmm13 = alpha (copy)

    # Load pointer arguments
    movq    312(%rsp), %rax  # rax = tmp
    movq    320(%rsp), %r12  # r12 = A
    movq    328(%rsp), %r13  # r13 = B
    movq    336(%rsp), %r14  # r14 = C
    movq    344(%rsp), %r15  # r15 = D

    # Save nl (rcx) to rbp since we'll clobber rcx
    movq    %rcx, %rbp       # rbp = nl

    # Register usage:
    # rdi = ni, rsi = nj, rdx = nk, rbp = nl
    # r12 = A, r13 = B, r14 = C, r15 = D, rax = tmp
    # xmm13 = alpha, xmm14 = beta, xmm15 = alpha
    # r8 = i, r9 = j or l, rbx = k or j (inner loop)

    # ============================================
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ============================================
    xorq    %r8, %r8         # i = 0

.L_phase1_i:
    xorq    %r9, %r9         # j = 0

.L_phase1_j:
    xorpd   %xmm0, %xmm0     # sum = 0.0
    xorq    %rbx, %rbx       # k = 0

.L_phase1_k:
    # A[i][k] at r12 + i*nk + k
    movq    %r8, %rax
    imulq   %rdx, %rax       # rax = i * nk
    addq    %rbx, %rax       # rax = i*nk + k
    addq    %r12, %rax       # rax = &A[i][k]
    movlpd  (%rax), %xmm1    # xmm1 = A[i][k]

    # B[k][j] at r13 + k*nj + j
    movq    %rbx, %rax
    imulq   %rsi, %rax       # rax = k * nj
    addq    %r9, %rax        # rax = k*nj + j
    addq    %r13, %rax       # rax = &B[k][j]
    movlpd  (%rax), %xmm2    # xmm2 = B[k][j]

    mulsd   %xmm1, %xmm2     # xmm2 = A[i][k] * B[k][j]
    addsd   %xmm2, %xmm0     # sum += product

    incq    %rbx
    cmpq    %rdx, %rbx
    jb      .L_phase1_k

    mulsd   %xmm13, %xmm0    # xmm0 = alpha * sum

    # Store to tmp[i][j] at rax + i*nj + j
    movq    312(%rsp), %rax  # rax = tmp
    movq    %r8, %rcx
    imulq   %rsi, %rcx       # rcx = i * nj
    addq    %r9, %rcx        # rcx = i*nj + j
    addq    %rax, %rcx       # rcx = &tmp[i][j]
    movlpd  %xmm0, (%rcx)

    incq    %r9
    cmpq    %rsi, %r9
    jb      .L_phase1_j

    incq    %r8
    cmpq    %rdi, %r8
    jb      .L_phase1_i

    # ============================================
    # Phase 2: D[i][l] = sum_j tmp[i][j] * C[j][l] + beta * D[i][l]
    # ============================================
    xorq    %r8, %r8         # i = 0

.L_phase2_i:
    xorq    %r9, %r9         # l = 0

.L_phase2_l:
    xorpd   %xmm0, %xmm0     # sum = 0.0
    xorq    %rbx, %rbx       # j = 0

.L_phase2_j:
    # tmp[i][j] at rax + i*nj + j
    movq    312(%rsp), %rax  # rax = tmp
    movq    %r8, %rcx
    imulq   %rsi, %rcx       # rcx = i * nj
    addq    %rbx, %rcx       # rcx = i*nj + j
    addq    %rax, %rcx       # rcx = &tmp[i][j]
    movlpd  (%rcx), %xmm1    # xmm1 = tmp[i][j]

    # C[j][l] at r14 + j*nl + l
    movq    %rbx, %rax
    imulq   %rbp, %rax       # rax = j * nl (rbp = nl)
    addq    %r9, %rax        # rax = j*nl + l
    addq    %r14, %rax       # rax = &C[j][l]
    movlpd  (%rax), %xmm2    # xmm2 = C[j][l]

    mulsd   %xmm1, %xmm2     # xmm2 = tmp[i][j] * C[j][l]
    addsd   %xmm2, %xmm0     # sum += product

    incq    %rbx
    cmpq    %rsi, %rbx
    jb      .L_phase2_j

    # Load D[i][l] at r15 + i*nl + l
    movq    %r8, %rax
    imulq   %rbp, %rax       # rax = i * nl
    addq    %r9, %rax        # rax = i*nl + l
    addq    %r15, %rax       # rax = &D[i][l]
    movlpd  (%rax), %xmm1    # xmm1 = D[i][l]

    mulsd   %xmm14, %xmm1    # xmm1 = beta * D[i][l]
    addsd   %xmm0, %xmm1     # xmm1 = sum + beta * D[i][l] = new D[i][l]

    movlpd  %xmm1, (%rax)    # store back to D[i][l]

    incq    %r9
    cmpq    %rbp, %r9
    jb      .L_phase2_l

    incq    %r8
    cmpq    %rdi, %r8
    jb      .L_phase2_i

    # Epilogue
    addq    $256, %rsp
    popq    %rax
    popq    %rbx
    popq    %rbp
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .size mm2, .-mm2
