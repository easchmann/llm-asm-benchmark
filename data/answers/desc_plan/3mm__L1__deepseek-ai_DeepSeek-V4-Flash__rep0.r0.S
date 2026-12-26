    .text
    .globl mm3

# void mm3(long ni, long nj, long nk, long nl, long nm,
#         double *E, const double *A, const double *B,
#         double *F, const double *C, const double *D, double *G)

mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save matrix pointers into callee-saved registers
    movq %r9, %r15        # E -> r15
    movq 8(%rsp), %rbx    # A -> rbx
    movq 16(%rsp), %r12   # B -> r12
    movq 24(%rsp), %r9    # F -> r9  (caller-saved but kept)
    movq 32(%rsp), %r13   # C -> r13
    movq 40(%rsp), %r14   # D -> r14
    movq 48(%rsp), %rbp   # G -> rbp (will keep here)

    # Save loop parameter registers to callee-saved for use
    # We'll map: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # We need them across calls, but since no calls, we can keep
    # them in registers, but some are caller-saved.  Use r10-r11
    # as extra, plus rbp if needed.
    # Instead, we'll just use them directly in each phase, but be
    # careful not to clobber. We'll store sizes onto the stack.

    # Pick stack space for preserved counts
    subq $40, %rsp
    movq %rdi, 0(%rsp)   # ni
    movq %rsi, 8(%rsp)   # nj
    movq %rdx, 16(%rsp)  # nk
    movq %rcx, 24(%rsp)  # nl
    movq %r8, 32(%rsp)   # nm

    # ------------------------------------------------------------
    # Phase 1: E = A * B   (ni x nj, inner nk)
    # ------------------------------------------------------------
    movq 0(%rsp), %rdi   # ni
    xorq %rax, %rax      # i = 0
.L1_outer:
    cmpq %rdi, %rax
    jge .L1_done
    # For this i, set row base of A
    movq %rbx, %r11      # rowA = A + i*nk*8
    movq 16(%rsp), %rdx  # nk
    imulq %rax, %rdx
    shlq $3, %rdx
    addq %rdx, %r11

    movq 8(%rsp), %rsi   # nj
    xorq %rcx, %rcx      # j = 0
.L1_mid:
    cmpq %rsi, %rcx
    jge .L1_next_i
    # acc = 0.0
    xorpd %xmm0, %xmm0
    # pa = r11 (A row)
    # pb = B + j*8
    movq %r12, %r8
    shlq $3, %rcx
    addq %rcx, %r8
    shrq $3, %rcx
    movq 16(%rsp), %rdx  # nk
    # inner loop over k
.L1_inner:
    cmpq $0, %rdx
    jle .L1_store
    movsd (%r11), %xmm1
    movsd (%r8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r11
    movq 8(%rsp), %r10   # nj
    shlq $3, %r10
    addq %r10, %r8
    decq %rdx
    jmp .L1_inner
.L1_store:
    # E[i*nj + j] = acc
    movq %rax, %rdx
    imulq 8(%rsp), %rdx
    addq %rcx, %rdx
    shlq $3, %rdx
    movq %r15, %r10
    addq %rdx, %r10
    movsd %xmm0, (%r10)
    # restore r11 to current row base for next j
    movq %rbx, %r11
    movq 16(%rsp), %rdx
    imulq %rax, %rdx
    shlq $3, %rdx
    addq %rdx, %r11
    incq %rcx
    jmp .L1_mid
.L1_next_i:
    incq %rax
    jmp .L1_outer
.L1_done:

    # ------------------------------------------------------------
    # Phase 2: F = C * D   (nj x nl, inner nm)
    # ------------------------------------------------------------
    movq 8(%rsp), %rdi   # nj
    xorq %rax, %rax      # i = 0
.L2_outer:
    cmpq %rdi, %rax
    jge .L2_done
    # row of C
    movq %r13, %r11
    movq 32(%rsp), %rdx  # nm
    imulq %rax, %rdx
    shlq $3, %rdx
    addq %rdx, %r11

    movq 24(%rsp), %rsi  # nl
    xorq %rcx, %rcx      # j = 0
.L2_mid:
    cmpq %rsi, %rcx
    jge .L2_next_i
    xorpd %xmm0, %xmm0
    # pC = r11
    # pD = D + j*8
    movq %r14, %r8
    shlq $3, %rcx
    addq %rcx, %r8
    shrq $3, %rcx
    movq 32(%rsp), %rdx  # nm
.L2_inner:
    cmpq $0, %rdx
    jle .L2_store
    movsd (%r11), %xmm1
    movsd (%r8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r11
    movq 24(%rsp), %r10  # nl
    shlq $3, %r10
    addq %r10, %r8
    decq %rdx
    jmp .L2_inner
.L2_store:
    # F[i*nl + j] = acc
    movq %rax, %rdx
    imulq 24(%rsp), %rdx
    addq %rcx, %rdx
    shlq $3, %rdx
    movq %r9, %r10
    addq %rdx, %r10
    movsd %xmm0, (%r10)
    movq %r13, %r11
    movq 32(%rsp), %rdx
    imulq %rax, %rdx
    shlq $3, %rdx
    addq %rdx, %r11
    incq %rcx
    jmp .L2_mid
.L2_next_i:
    incq %rax
    jmp .L2_outer
.L2_done:

    # ------------------------------------------------------------
    # Phase 3: G = E * F   (ni x nl, inner nj)
    # ------------------------------------------------------------
    movq 0(%rsp), %rdi   # ni
    xorq %rax, %rax      # i = 0
.L3_outer:
    cmpq %rdi, %rax
    jge .L3_done
    # row of E
    movq %r15, %r11
    movq 8(%rsp), %rdx   # nj
    imulq %rax, %rdx
    shlq $3, %rdx
    addq %rdx, %r11

    movq 24(%rsp), %rsi  # nl
    xorq %rcx, %rcx      # j = 0
.L3_mid:
    cmpq %rsi, %rcx
    jge .L3_next_i
    xorpd %xmm0, %xmm0
    # pE = r11
    # pF = F + j*8
    movq %r9, %r8
    shlq $3, %rcx
    addq %rcx, %r8
    shrq $3, %rcx
    movq 8(%rsp), %rdx   # nj
.L3_inner:
    cmpq $0, %rdx
    jle .L3_store
    movsd (%r11), %xmm1
    movsd (%r8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r11
    movq 24(%rsp), %r10  # nl
    shlq $3, %r10
    addq %r10, %r8
    decq %rdx
    jmp .L3_inner
.L3_store:
    # G[i*nl + j] = acc
    movq %rax, %rdx
    imulq 24(%rsp), %rdx
    addq %rcx, %rdx
    shlq $3, %rdx
    movq %rbp, %r10
    addq %rdx, %r10
    movsd %xmm0, (%r10)
    movq %r15, %r11
    movq 8(%rsp), %rdx
    imulq %rax, %rdx
    shlq $3, %rdx
    addq %rdx, %r11
    incq %rcx
    jmp .L3_mid
.L3_next_i:
    incq %rax
    jmp .L3_outer
.L3_done:

    # restore stack and registers
    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
