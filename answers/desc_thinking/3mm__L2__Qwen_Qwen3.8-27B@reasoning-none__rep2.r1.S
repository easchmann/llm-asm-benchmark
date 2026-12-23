# mm3: G = (A*B) * (C*D)
# A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl
# E: ni x nj (scratch, = A*B)
# F: nj x nl (scratch, = C*D)
# G: ni x nl (output, = E*F)
# All row-major, 8-byte doubles.
#
# Args (System V AMD64):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   r8  = nm, r9 = E
#   [rsp+40] = A
#   [rsp+48] = B
#   [rsp+56] = C
#   [rsp+64] = D
#   [rsp+72] = F
#   [rsp+80] = G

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

    subq    $96, %rsp

    # Save arguments to local stack variables
    # [rbp-8]  = ni
    # [rbp-16] = nj
    # [rbp-24] = nk
    # [rbp-32] = nl
    # [rbp-40] = nm
    # [rbp-48] = E
    # [rbp-56] = A
    # [rbp-64] = B
    # [rbp-72] = C
    # [rbp-80] = D
    # [rbp-88] = F
    # [rbp-96] = G

    movq    %rdi, -8(%rbp)     # ni
    movq    %rsi, -16(%rbp)    # nj
    movq    %rdx, -24(%rbp)    # nk
    movq    %rcx, -32(%rbp)    # nl
    movq    %r8,  -40(%rbp)    # nm
    movq    %r9,  -48(%rbp)    # E

    movq    40(%rbp), %r12     # A
    movq    48(%rbp), %r13     # B
    movq    56(%rbp), %r14     # C
    movq    64(%rbp), %r15     # D
    movq    72(%rbp), %rbx     # F
    movq    80(%rbp), %rax     # G

    movq    %r12, -56(%rbp)    # A
    movq    %r13, -64(%rbp)    # B
    movq    %r14, -72(%rbp)    # C
    movq    %r15, -80(%rbp)    # D
    movq    %rbx, -88(%rbp)    # F
    movq    %rax, -96(%rbp)    # G

    # =========================================================================
    # Step 1: Compute E = A * B
    # E is ni x nj, A is ni x nk, B is nk x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # =========================================================================

    movq    -8(%rbp), %r15     # r15 = ni
    movq    -16(%rbp), %r14    # r14 = nj
    movq    -24(%rbp), %r13    # r13 = nk
    movq    -48(%rbp), %r12    # r12 = E
    movq    -56(%rbp), %rbx    # rbx = A
    movq    -64(%rbp), %rax    # rax = B

    # i loop
    xorq    %rdi, %rdi         # i = 0
.L_loop_i_AB:
    cmpq    %r15, %rdi
    jge     .L_end_AB

    # Compute base pointers for row i
    movq    %rdi, %rsi
    imulq   %r13, %rsi         # rsi = i * nk
    leaq    (%rbx, %rsi, 8), %rcx   # rcx = &A[i][0]

    movq    %rdi, %rsi
    imulq   %r14, %rsi         # rsi = i * nj
    leaq    (%r12, %rsi, 8), %rdx   # rdx = &E[i][0]

    # j loop
    xorq    %r8, %r8           # j = 0
.L_loop_j_AB:
    cmpq    %r14, %r8
    jge     .L_next_i_AB

    # Compute E[i][j]
    xorpd   %xmm0, %xmm0       # sum = 0

    # k loop
    xorq    %r9, %r9           # k = 0
.L_loop_k_AB:
    cmpq    %r13, %r9
    jge     .L_done_k_AB

    # Load A[i][k]
    leaq    (%rcx, %r9, 8), %r10
    movsd   (%r10), %xmm1

    # Load B[k][j] = B + k*nj + j
    movq    %r9, %r11
    imulq   %r14, %r11         # r11 = k * nj
    addq    %r8, %r11          # r11 = k*nj + j
    leaq    (%rax, %r11, 8), %r10
    movsd   (%r10), %xmm2

    # sum += A[i][k] * B[k][j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r9
    jmp     .L_loop_k_AB

.L_done_k_AB:
    # Store E[i][j]
    leaq    (%rdx, %r8, 8), %r10
    movsd   %xmm0, (%r10)

    incq    %r8
    jmp     .L_loop_j_AB

.L_next_i_AB:
    incq    %rdi
    jmp     .L_loop_i_AB

.L_end_AB:
    # =========================================================================
    # Step 2: Compute F = C * D
    # F is nj x nl, C is nj x nm, D is nm x nl
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    # =========================================================================

    movq    -16(%rbp), %r15    # r15 = nj (rows of C and F)
    movq    -32(%rbp), %r14    # r14 = nl (cols of D and F)
    movq    -40(%rbp), %r13    # r13 = nm (inner dim)
    movq    -88(%rbp), %r12    # r12 = F
    movq    -72(%rbp), %rbx    # rbx = C
    movq    -80(%rbp), %rax    # rax = D

    # i loop
    xorq    %rdi, %rdi         # i = 0
.L_loop_i_CD:
    cmpq    %r15, %rdi
    jge     .L_end_CD

    # Compute base pointers for row i
    movq    %rdi, %rsi
    imulq   %r13, %rsi         # rsi = i * nm
    leaq    (%rbx, %rsi, 8), %rcx   # rcx = &C[i][0]

    movq    %rdi, %rsi
    imulq   %r14, %rsi         # rsi = i * nl
    leaq    (%r12, %rsi, 8), %rdx   # rdx = &F[i][0]

    # j loop
    xorq    %r8, %r8           # j = 0
.L_loop_j_CD:
    cmpq    %r14, %r8
    jge     .L_next_i_CD

    # Compute F[i][j]
    xorpd   %xmm0, %xmm0       # sum = 0

    # k loop
    xorq    %r9, %r9           # k = 0
.L_loop_k_CD:
    cmpq    %r13, %r9
    jge     .L_done_k_CD

    # Load C[i][k]
    leaq    (%rcx, %r9, 8), %r10
    movsd   (%r10), %xmm1

    # Load D[k][j] = D + k*nl + j
    movq    %r9, %r11
    imulq   %r14, %r11         # r11 = k * nl
    addq    %r8, %r11          # r11 = k*nl + j
    leaq    (%rax, %r11, 8), %r10
    movsd   (%r10), %xmm2

    # sum += C[i][k] * D[k][j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r9
    jmp     .L_loop_k_CD

.L_done_k_CD:
    # Store F[i][j]
    leaq    (%rdx, %r8, 8), %r10
    movsd   %xmm0, (%r10)

    incq    %r8
    jmp     .L_loop_j_CD

.L_next_i_CD:
    incq    %rdi
    jmp     .L_loop_i_CD

.L_end_CD:
    # =========================================================================
    # Step 3: Compute G = E * F
    # G is ni x nl, E is ni x nj, F is nj x nl
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # =========================================================================

    movq    -8(%rbp), %r15     # r15 = ni
    movq    -32(%rbp), %r14    # r14 = nl
    movq    -16(%rbp), %r13    # r13 = nj (inner dim)
    movq    -48(%rbp), %r12    # r12 = E
    movq    -88(%rbp), %rbx    # rbx = F
    movq    -96(%rbp), %rax    # rax = G

    # i loop
    xorq    %rdi, %rdi         # i = 0
.L_loop_i_EF:
    cmpq    %r15, %rdi
    jge     .L_end_EF

    # Compute base pointers for row i
    movq    %rdi, %rsi
    imulq   %r13, %rsi         # rsi = i * nj
    leaq    (%r12, %rsi, 8), %rcx   # rcx = &E[i][0]

    movq    %rdi, %rsi
    imulq   %r14, %rsi         # rsi = i * nl
    leaq    (%rax, %rsi, 8), %rdx   # rdx = &G[i][0]

    # j loop
    xorq    %r8, %r8           # j = 0
.L_loop_j_EF:
    cmpq    %r14, %r8
    jge     .L_next_i_EF

    # Compute G[i][j]
    xorpd   %xmm0, %xmm0       # sum = 0

    # k loop
    xorq    %r9, %r9           # k = 0
.L_loop_k_EF:
    cmpq    %r13, %r9
    jge     .L_done_k_EF

    # Load E[i][k]
    leaq    (%rcx, %r9, 8), %r10
    movsd   (%r10), %xmm1

    # Load F[k][j] = F + k*nl + j
    movq    %r9, %r11
    imulq   %r14, %r11         # r11 = k * nl
    addq    %r8, %r11          # r11 = k*nl + j
    leaq    (%rbx, %r11, 8), %r10
    movsd   (%r10), %xmm2

    # sum += E[i][k] * F[k][j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r9
    jmp     .L_loop_k_EF

.L_done_k_EF:
    # Store G[i][j]
    leaq    (%rdx, %r8, 8), %r10
    movsd   %xmm0, (%r10)

    incq    %r8
    jmp     .L_loop_j_EF

.L_next_i_EF:
    incq    %rdi
    jmp     .L_loop_i_EF

.L_end_EF:
    # Done
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
