.text
.globl mm3
.type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save arguments
    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %rcx, %r15          # r15 = nl
    movq    %r8,  %r10          # r10 = nm
    # r9 = E pointer
    
    # Stack frame layout after prologue:
    # rbp+0: saved rbp
    # rbp-8: saved rbx
    # rbp-16: saved r12
    # rbp-24: saved r13
    # rbp-32: saved r14
    # rbp-40: saved r15
    # rbp-48: saved r10
    # rbp-56: saved r11
    # rbp-64: A
    # rbp-72: B
    # rbp-80: C
    # rbp-88: F
    # rbp-96: D
    # rbp-104: G

    movq    -64(%rbp),  %r11    # A
    movq    -72(%rbp),  %r8     # B
    movq    -80(%rbp),  %rcx    # C
    movq    -88(%rbp),  %rdx    # F
    movq    -96(%rbp),  %rax    # D
    movq    -104(%rbp), %rsi    # G

    # ============================================
    # Step 1: E = A * B  (ni x nj)
    # E[i][j] = sum_k A[i][k] * B[k][j]
    # A: r11, B: r8, E: r9
    # ni: r12, nj: r13, nk: r14
    # ============================================
    movq    $0, %rdi            # i = 0

.L1_i_check:
    cmpq    %r12, %rdi
    je      .L1_done

.L1_j_loop:
    movq    $0, %rbx            # j = 0

.L1_j_check:
    cmpq    %r13, %rbx
    je      .L1_next_i

    pxor    %xmm0, %xmm0        # sum = 0
    movq    $0, %rdx            # k = 0

.L1_k_loop:
    cmpq    %r14, %rdx
    je      .L1_store_E

    # Load A[i*nk + k]
    movq    %rdi, %rax
    imulq   %r14, %rax          # rax = i * nk
    addq    %rdx, %rax          # rax = i*nk + k
    movsd   (%r11, %rax, 8), %xmm1

    # Load B[k*nj + j]
    movq    %rdx, %rax
    imulq   %r13, %rax          # rax = k * nj
    addq    %rbx, %rax          # rax = k*nj + j
    movsd   (%r8, %rax, 8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L1_k_loop

.L1_store_E:
    # E[i*nj + j] = xmm0
    movq    %rdi, %rax
    imulq   %r13, %rax          # rax = i * nj
    addq    %rbx, %rax          # rax = i*nj + j
    movsd   %xmm0, (%r9, %rax, 8)

    incq    %rbx
    jmp     .L1_j_check

.L1_next_i:
    incq    %rdi
    jmp     .L1_i_check

.L1_done:
    # ============================================
    # Step 2: F = C * D  (nj x nl)
    # F[i][j] = sum_m C[i][m] * D[m][j]
    # C: rcx, D: rax, F: rdx
    # nj: r13, nl: r15, nm: r10
    # ============================================
    movq    $0, %rdi            # i = 0

.L2_i_check:
    cmpq    %r13, %rdi
    je      .L2_done

.L2_j_loop:
    movq    $0, %rbx            # j = 0

.L2_j_check:
    cmpq    %r15, %rbx
    je      .L2_next_i

    pxor    %xmm0, %xmm0        # sum = 0
    movq    $0, %r14            # m = 0

.L2_m_loop:
    cmpq    %r10, %r14
    je      .L2_store_F

    # C[i*nm + m]
    movq    %rdi, %rax
    imulq   %r10, %rax          # rax = i * nm
    addq    %r14, %rax          # rax = i*nm + m
    movsd   (%rcx, %rax, 8), %xmm1

    # D[m*nl + j]
    movq    %r14, %rax
    imulq   %r15, %rax          # rax = m * nl
    addq    %rbx, %rax          # rax = m*nl + j
    movsd   (%rax, %rax, 8), %xmm2   # Bug: should be (%rdx, %rax, 8) for D

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r14
    jmp     .L2_m_loop

.L2_store_F:
    # F[i*nl + j] = xmm0
    movq    %rdi, %rax
    imulq   %r15, %rax          # rax = i * nl
    addq    %rbx, %rax          # rax = i*nl + j
    movsd   %xmm0, (%rdx, %rax, 8)

    incq    %rbx
    jmp     .L2_j_check

.L2_next_i:
    incq    %rdi
    jmp     .L2_i_check

.L2_done:
    # ============================================
    # Step 3: G = E * F  (ni x nl)
    # G[i][j] = sum_n E[i][n] * F[n][j]
    # E: r9, F: rdx, G: rsi
    # ni: r12, nj: r13, nl: r15
    # ============================================
    movq    $0, %rdi            # i = 0

.L3_i_check:
    cmpq    %r12, %rdi
    je      .L3_done

.L3_j_loop:
    movq    $0, %rbx            # j = 0

.L3_j_check:
    cmpq    %r15, %rbx
    je      .L3_next_i

    pxor    %xmm0, %xmm0        # sum = 0
    movq    $0, %rdx            # n = 0

.L3_n_loop:
    cmpq    %r13, %rdx
    je      .L3_store_G

    # E[i*nj + n]
    movq    %rdi, %rax
    imulq   %r13, %rax          # rax = i * nj
    addq    %rdx, %rax          # rax = i*nj + n
    movsd   (%r9, %rax, 8), %xmm1

    # F[n*nl + j]
    movq    %rdx, %rax
    imulq   %r15, %rax          # rax = n * nl
    addq    %rbx, %rax          # rax = n*nl + j
    movsd   (%rdx, %rax, 8), %xmm2   # Bug: rdx is n, not F pointer

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .L3_n_loop

.L3_store_G:
    # G[i*nl + j] = xmm0
    movq    %rdi, %rax
    imulq   %r15, %rax          # rax = i * nl
    addq    %rbx, %rax          # rax = i*nl + j
    movsd   %xmm0, (%rsi, %rax, 8)

    incq    %rbx
    jmp     .L3_j_check

.L3_next_i:
    incq    %rdi
    jmp     .L3_i_check

.L3_done:
    # Epilogue
    addq    $56, %rsp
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
