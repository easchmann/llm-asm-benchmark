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
    movq   %rdi, 0(%rsp)
    movq   %rsi, 8(%rsp)
    movq   %rdx, 16(%rsp)
    movq   %rcx, 24(%rsp)
    movq   %r8,  32(%rsp)
    movq   %r9,  40(%rsp)

    # The original arguments on stack are now at [rsp+96+8] etc.
    movq   104(%rsp), 48(%rsp)    # A
    movq   112(%rsp), 56(%rsp)    # B
    movq   120(%rsp), 64(%rsp)    # F
    movq   128(%rsp), 72(%rsp)    # C
    movq   136(%rsp), 80(%rsp)    # D
    movq   144(%rsp), 88(%rsp)    # G

    # ============================================================
    # Step 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # ============================================================
    # i loop
    movq   $0, %r10          # i = 0
    movq   0(%rsp), %r11     # r11 = ni
loop_i_e:
    cmpq   %r11, %r10
    jge    done_e

    # j loop
    movq   $0, %r12          # j = 0
    movq   8(%rsp), %r13     # r13 = nj
loop_j_e:
    cmpq   %r13, %r12
    jge    inc_i_e

    # Compute E[i][j] = 0, then accumulate
    # E offset: i*nj + j
    movq   %r10, %rax
    movq   8(%rsp), %rcx
    imulq  %rcx, %rax
    addq   %r12, %rax
    movq   40(%rsp), %rcx
    leaq   (%rcx,%rax,8), %rax   # rax = &E[i][j]

    # k loop: accumulate
    xorpd  %xmm0, %xmm0    # accumulator = 0.0
    movq   $0, %r14        # k = 0
    movq   16(%rsp), %r15  # r15 = nk
loop_k_e:
    cmpq   %r15, %r14
    jge    done_k_e

    # A[i][k]: offset = i*nk + k
    movq   %r10, %rbx
    movq   16(%rsp), %rcx
    imulq  %rcx, %rbx
    addq   %r14, %rbx
    movq   48(%rsp), %rcx  # A ptr
    leaq   (%rcx,%rbx,8), %rcx
    movsd  (%rcx), %xmm1

    # B[k][j]: offset = k*nj + j
    movq   %r14, %rbx
    movq   8(%rsp), %rcx   # nj
    imulq  %rcx, %rbx
    addq   %r12, %rbx
    movq   56(%rsp), %rcx  # B ptr
    leaq   (%rcx,%rbx,8), %rcx
    movsd  (%rcx), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    incq   %r14
    jmp    loop_k_e

done_k_e:
    movsd  %xmm0, (%rax)   # store E[i][j]

    incq   %r12
    jmp    loop_j_e

inc_i_e:
    incq   %r10
    jmp    loop_i_e

done_e:
    # ============================================================
    # Step 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    # ============================================================
    movq   $0, %r10          # i = 0
    movq   8(%rsp), %r11     # r11 = nj
loop_i_f:
    cmpq   %r11, %r10
    jge    done_f

    movq   $0, %r12          # j = 0
    movq   24(%rsp), %r13    # r13 = nl
loop_j_f:
    cmpq   %r13, %r12
    jge    inc_i_f

    # F[i][j] offset: i*nl + j
    movq   %r10, %rax
    movq   24(%rsp), %rcx
    imulq  %rcx, %rax
    addq   %r12, %rax
    movq   64(%rsp), %rcx
    leaq   (%rcx,%rax,8), %rax   # rax = &F[i][j]

    xorpd  %xmm0, %xmm0    # accumulator = 0.0
    movq   $0, %r14        # k = 0
    movq   32(%rsp), %r15  # r15 = nm
loop_k_f:
    cmpq   %r15, %r14
    jge    done_k_f

    # C[i][k]: offset = i*nm + k
    movq   %r10, %rbx
    movq   32(%rsp), %rcx
    imulq  %rcx, %rbx
    addq   %r14, %rbx
    movq   72(%rsp), %rcx  # C ptr
    leaq   (%rcx,%rbx,8), %rcx
    movsd  (%rcx), %xmm1

    # D[k][j]: offset = k*nl + j
    movq   %r14, %rbx
    movq   24(%rsp), %rcx  # nl
    imulq  %rcx, %rbx
    addq   %r12, %rbx
    movq   80(%rsp), %rcx  # D ptr
    leaq   (%rcx,%rbx,8), %rcx
    movsd  (%rcx), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    incq   %r14
    jmp    loop_k_f

done_k_f:
    movsd  %xmm0, (%rax)   # store F[i][j]

    incq   %r12
    jmp    loop_j_f

inc_i_f:
    incq   %r10
    jmp    loop_i_f

done_f:
    # ============================================================
    # Step 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # ============================================================
    movq   $0, %r10          # i = 0
    movq   0(%rsp), %r11     # r11 = ni
loop_i_g:
    cmpq   %r11, %r10
    jge    done_g

    movq   $0, %r12          # j = 0
    movq   24(%rsp), %r13    # r13 = nl
loop_j_g:
    cmpq   %r13, %r12
    jge    inc_i_g

    # G[i][j] offset: i*nl + j
    movq   %r10, %rax
    movq   24(%rsp), %rcx
    imulq  %rcx, %rax
    addq   %r12, %rax
    movq   88(%rsp), %rcx
    leaq   (%rcx,%rax,8), %rax   # rax = &G[i][j]

    xorpd  %xmm0, %xmm0    # accumulator = 0.0
    movq   $0, %r14        # k = 0
    movq   8(%rsp), %r15   # r15 = nj
loop_k_g:
    cmpq   %r15, %r14
    jge    done_k_g

    # E[i][k]: offset = i*nj + k
    movq   %r10, %rbx
    movq   8(%rsp), %rcx
    imulq  %rcx, %rbx
    addq   %r14, %rbx
    movq   40(%rsp), %rcx  # E ptr
    leaq   (%rcx,%rbx,8), %rcx
    movsd  (%rcx), %xmm1

    # F[k][j]: offset = k*nl + j
    movq   %r14, %rbx
    movq   24(%rsp), %rcx
    imulq  %rcx, %rbx
    addq   %r12, %rbx
    movq   64(%rsp), %rcx  # F ptr
    leaq   (%rcx,%rbx,8), %rcx
    movsd  (%rcx), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    incq   %r14
    jmp    loop_k_g

done_k_g:
    movsd  %xmm0, (%rax)   # store G[i][j]

    incq   %r12
    jmp    loop_j_g

inc_i_g:
    incq   %r10
    jmp    loop_i_g

done_g:
    # Epilogue
    addq   $96, %rsp
    popq   %r11
    popq   %r10
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

    .size mm3, .-mm3
