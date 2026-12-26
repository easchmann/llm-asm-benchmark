/*
 * mm2 - x86-64 assembly implementation
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Phase 1: tmp = alpha * (A * B)  where A is ni×nk, B is nk×nj, tmp is ni×nj
 * Phase 2: D = beta * D + (tmp * C)  where C is nj×nl, D is ni×nl
 *
 * All matrices are row-major.
 */

    .globl mm2
    .text

mm2:
    # Prologue
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # Save floating point arguments (alpha in xmm0, beta in xmm1 at entry)
    # We'll keep them in xmm0 and xmm1 throughout

    # Load sizes into callee-saved registers
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl

    # Load pointers from stack
    # After 7 pushes (56 bytes), original args are at:
    # new_rsp + 64 = tmp, new_rsp + 72 = A, new_rsp + 80 = B,
    # new_rsp + 88 = C, new_rsp + 96 = D
    movq    64(%rsp), %rbx  # tmp
    movq    72(%rsp), %r11  # A (r11 is volatile, will use as pointer)
    movq    80(%rsp), %r10  # B (r10 is volatile, will use as pointer)

    # We need C and D pointers. Let's use different registers.
    # Actually, let me reorganize. I'll use:
    # rax = A, rcx = B, rdx = C, rsi = D
    # rbx = tmp (callee-saved)
    # Let me reload properly.

    # Clear previous assignments
    # A was in r11, B was in r10. Let me move them to proper regs.
    movq    %r11, %rax      # rax = A
    movq    %r10, %rcx      # rcx = B

    # Load C and D
    movq    88(%rsp), %rdx  # rdx = C
    movq    96(%rsp), %rsi  # rsi = D

    # Now we have:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl
    # rbx = tmp, rax = A, rcx = B, rdx = C, rsi = D
    # xmm0 = alpha, xmm1 = beta

    # ============================================
    # Phase 1: tmp = alpha * (A * B)
    # Scalar triple loop: i, j, k
    # ============================================

    xorl    %r8d, %r8d      # i = 0

.p1_i_loop:
    cmpq    %r12, %r8
    jge     .p1_done        # i >= ni

    xorl    %r9d, %r9d      # j = 0

.p1_j_loop:
    cmpq    %r13, %r9
    jge     .p1_next_i      # j >= nj

    # sum = 0.0
    xorpd   %xmm2, %xmm2

    xorl    %r10d, %r10d    # k = 0

.p1_k_loop:
    cmpq    %r14, %r10
    jge     .p1_k_done      # k >= nk

    # Load A[i][k] = A[i*nk + k]
    # addr = rax + (i * nk + k) * 8
    movq    %r8, %r11
    imulq   %r14, %r11      # r11 = i * nk
    addq    %r10, %r11      # r11 = i * nk + k
    leaq    (, %r11, 8), %r11   # r11 = (i*nk+k) * 8
    addq    %rax, %r11          # r11 = address of A[i][k]
    movsd   %r11, %xmm3

    # Load B[k][j] = B[k*nj + j]
    # addr = rcx + (k * nj + j) * 8
    movq    %r10, %r11
    imulq   %r13, %r11      # r11 = k * nj
    addq    %r9, %r11       # r11 = k * nj + j
    leaq    (, %r11, 8), %r11   # r11 = (k*nj+j) * 8
    addq    %rcx, %r11          # r11 = address of B[k][j]
    movsd   %r11, %xmm4

    # sum += A[i][k] * B[k][j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %r10
    jmp     .p1_k_loop

.p1_k_done:
    # tmp[i][j] = alpha * sum
    # addr = rbx + (i * nj + j) * 8
    movq    %r8, %r11
    imulq   %r13, %r11      # r11 = i * nj
    addq    %r9, %r11       # r11 = i * nj + j
    leaq    (, %r11, 8), %r11   # r11 = (i*nj+j) * 8
    addq    %rbx, %r11          # r11 = address of tmp[i][j]

    mulsd   %xmm0, %xmm2      # xmm2 = alpha * sum
    movsd   %xmm2, %r11       # store to tmp

    incq    %r9
    jmp     .p1_j_loop

.p1_next_i:
    incq    %r8
    jmp     .p1_i_loop

.p1_done:
    # ============================================
    # Phase 2: D = beta * D + (tmp * C)
    # Scalar triple loop: i, j, k
    # ============================================

    xorl    %r8d, %r8d      # i = 0

.p2_i_loop:
    cmpq    %r12, %r8
    jge     .p2_done        # i >= ni

    xorl    %r9d, %r9d      # j = 0

.p2_j_loop:
    cmpq    %r15, %r9
    jge     .p2_next_i      # j >= nl

    # sum = 0.0
    xorpd   %xmm2, %xmm2

    xorl    %r10d, %r10d    # k = 0

.p2_k_loop:
    cmpq    %r13, %r10
    jge     .p2_k_done      # k >= nj

    # Load tmp[i][k] = tmp[i*nj + k]
    # addr = rbx + (i * nj + k) * 8
    movq    %r8, %r11
    imulq   %r13, %r11      # r11 = i * nj
    addq    %r10, %r11      # r11 = i * nj + k
    leaq    (, %r11, 8), %r11   # r11 = (i*nj+k) * 8
    addq    %rbx, %r11          # r11 = address of tmp[i][k]
    movsd   %r11, %xmm3

    # Load C[k][j] = C[k*nl + j]
    # addr = rdx + (k * nl + j) * 8
    movq    %r10, %r11
    imulq   %r15, %r11      # r11 = k * nl
    addq    %r9, %r11       # r11 = k * nl + j
    leaq    (, %r11, 8), %r11   # r11 = (k*nl+j) * 8
    addq    %rdx, %r11          # r11 = address of C[k][j]
    movsd   %r11, %xmm4

    # sum += tmp[i][k] * C[k][j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %r10
    jmp     .p2_k_loop

.p2_k_done:
    # D[i][j] = beta * D[i][j] + sum
    # addr = rsi + (i * nl + j) * 8
    movq    %r8, %r11
    imulq   %r15, %r11      # r11 = i * nl
    addq    %r9, %r11       # r11 = i * nl + j
    leaq    (, %r11, 8), %r11   # r11 = (i*nl+j) * 8
    addq    %rsi, %r11          # r11 = address of D[i][j]

    # Load D[i][j]
    movsd   %r11, %xmm3

    # D[i][j] = beta * D[i][j] + sum
    mulsd   %xmm1, %xmm3      # xmm3 = beta * D[i][j]
    addsd   %xmm2, %xmm3      # xmm3 = beta * D[i][j] + sum

    # Store back to D[i][j]
    movsd   %xmm3, %r11

    incq    %r9
    jmp     .p2_j_loop

.p2_next_i:
    incq    %r8
    jmp     .p2_i_loop

.p2_done:
    # Epilogue: restore callee-saved registers
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
