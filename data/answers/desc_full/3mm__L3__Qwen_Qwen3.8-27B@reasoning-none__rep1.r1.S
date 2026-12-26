    .text
    .globl mm3
    .type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V x86-64 calling convention:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   r8  = nm
#   r9  = E
#   [rsp+8]  = A
#   [rsp+16] = B
#   [rsp+24] = F
#   [rsp+32] = C
#   [rsp+40] = D
#   [rsp+48] = G
#
# Computes:
#   E = A * B   (ni x nj)
#   F = C * D   (nj x nl)
#   G = E * F   (ni x nl)

    .p2align 4
mm3:
    # Save all callee-saved registers and some volatile ones we'll use
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r10
    push   %r11

    # Set up stack frame with space for locals
    sub    $96, %rsp

    # Save arguments to stack locals
    # [rsp+0]  = ni
    # [rsp+8]  = nj
    # [rsp+16] = nk
    # [rsp+24] = nl
    # [rsp+32] = nm
    # [rsp+40] = E
    # [rsp+48] = A
    # [rsp+56] = B
    # [rsp+64] = F
    # [rsp+72] = C
    # [rsp+80] = D
    # [rsp+88] = G
    mov    %rdi, 0(%rsp)    # ni
    mov    %rsi, 8(%rsp)    # nj
    mov    %rdx, 16(%rsp)   # nk
    mov    %rcx, 24(%rsp)   # nl
    mov    %r8,  32(%rsp)   # nm
    mov    %r9,  40(%rsp)   # E
    mov    8(%rsp+96+8), 48(%rsp)    # A
    mov    8(%rsp+96+16), 56(%rsp)   # B
    mov    8(%rsp+96+24), 64(%rsp)   # F
    mov    8(%rsp+96+32), 72(%rsp)   # C
    mov    8(%rsp+96+40), 80(%rsp)   # D
    mov    8(%rsp+96+48), 88(%rsp)   # G

    # ============================================================
    # Step 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # ============================================================
    # i loop
    mov    $0, %r10          # i = 0
    mov    0(%rsp), %r11     # r11 = ni
loop_i_e:
    cmp    %r11, %r10
    jge    done_e

    # j loop
    mov    $0, %r12          # j = 0
    mov    8(%rsp), %r13     # r13 = nj
loop_j_e:
    cmp    %r13, %r12
    jge    inc_i_e

    # Compute E[i][j] = 0, then accumulate
    # E offset: i*nj + j
    mov    %r10, %rax
    mov    8(%rsp), %rcx
    imul   %rcx, %rax
    add    %r12, %rax
    mov    40(%rsp), %rcx
    lea    (%rcx,%rax,8), %rax   # rax = &E[i][j]

    # k loop: accumulate
    xor    %xmm0, %xmm0    # accumulator = 0.0
    mov    $0, %r14        # k = 0
    mov    16(%rsp), %r15  # r15 = nk
loop_k_e:
    cmp    %r15, %r14
    jge    done_k_e

    # A[i][k]: offset = i*nk + k
    mov    %r10, %rbx
    mov    16(%rsp), %rcx
    imul   %rcx, %rbx
    add    %r14, %rbx
    mov    48(%rsp), %rcx  # A ptr
    lea    (%rcx,%rbx,8), %rcx
    movsd  (%rcx), %xmm1

    # B[k][j]: offset = k*nj + j
    mov    %r14, %rbx
    mov    8(%rsp), %rcx   # nj
    imul   %rcx, %rbx
    add    %r12, %rbx
    mov    56(%rsp), %rcx  # B ptr
    lea    (%rcx,%rbx,8), %rcx
    movsd  (%rcx), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r14
    jmp    loop_k_e

done_k_e:
    movsd  %xmm0, (%rax)   # store E[i][j]

    inc    %r12
    jmp    loop_j_e

inc_i_e:
    inc    %r10
    jmp    loop_i_e

done_e:
    # ============================================================
    # Step 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    # ============================================================
    mov    $0, %r10          # i = 0
    mov    8(%rsp), %r11     # r11 = nj
loop_i_f:
    cmp    %r11, %r10
    jge    done_f

    mov    $0, %r12          # j = 0
    mov    24(%rsp), %r13    # r13 = nl
loop_j_f:
    cmp    %r13, %r12
    jge    inc_i_f

    # F[i][j] offset: i*nl + j
    mov    %r10, %rax
    mov    24(%rsp), %rcx
    imul   %rcx, %rax
    add    %r12, %rax
    mov    64(%rsp), %rcx
    lea    (%rcx,%rax,8), %rax   # rax = &F[i][j]

    xor    %xmm0, %xmm0    # accumulator = 0.0
    mov    $0, %r14        # k = 0
    mov    32(%rsp), %r15  # r15 = nm
loop_k_f:
    cmp    %r15, %r14
    jge    done_k_f

    # C[i][k]: offset = i*nm + k
    mov    %r10, %rbx
    mov    32(%rsp), %rcx
    imul   %rcx, %rbx
    add    %r14, %rbx
    mov    72(%rsp), %rcx  # C ptr
    lea    (%rcx,%rbx,8), %rcx
    movsd  (%rcx), %xmm1

    # D[k][j]: offset = k*nl + j
    mov    %r14, %rbx
    mov    24(%rsp), %rcx  # nl
    imul   %rcx, %rbx
    add    %r12, %rbx
    mov    80(%rsp), %rcx  # D ptr
    lea    (%rcx,%rbx,8), %rcx
    movsd  (%rcx), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r14
    jmp    loop_k_f

done_k_f:
    movsd  %xmm0, (%rax)   # store F[i][j]

    inc    %r12
    jmp    loop_j_f

inc_i_f:
    inc    %r10
    jmp    loop_i_f

done_f:
    # ============================================================
    # Step 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # ============================================================
    mov    $0, %r10          # i = 0
    mov    0(%rsp), %r11     # r11 = ni
loop_i_g:
    cmp    %r11, %r10
    jge    done_g

    mov    $0, %r12          # j = 0
    mov    24(%rsp), %r13    # r13 = nl
loop_j_g:
    cmp    %r13, %r12
    jge    inc_i_g

    # G[i][j] offset: i*nl + j
    mov    %r10, %rax
    mov    24(%rsp), %rcx
    imul   %rcx, %rax
    add    %r12, %rax
    mov    88(%rsp), %rcx
    lea    (%rcx,%rax,8), %rax   # rax = &G[i][j]

    xor    %xmm0, %xmm0    # accumulator = 0.0
    mov    $0, %r14        # k = 0
    mov    8(%rsp), %r15   # r15 = nj
loop_k_g:
    cmp    %r15, %r14
    jge    done_k_g

    # E[i][k]: offset = i*nj + k
    mov    %r10, %rbx
    mov    8(%rsp), %rcx
    imul   %rcx, %rbx
    add    %r14, %rbx
    mov    40(%rsp), %rcx  # E ptr
    lea    (%rcx,%rbx,8), %rcx
    movsd  (%rcx), %xmm1

    # F[k][j]: offset = k*nl + j
    mov    %r14, %rbx
    mov    24(%rsp), %rcx  # nl
    imul   %rcx, %rbx
    add    %r12, %rbx
    mov    64(%rsp), %rcx  # F ptr
    lea    (%rcx,%rbx,8), %rcx
    movsd  (%rcx), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %r14
    jmp    loop_k_g

done_k_g:
    movsd  %xmm0, (%rax)   # store G[i][j]

    inc    %r12
    jmp    loop_j_g

inc_i_g:
    inc    %r10
    jmp    loop_i_g

done_g:
    # Epilogue
    add    $96, %rsp
    pop    %r11
    pop    %r10
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size mm3, .-mm3
