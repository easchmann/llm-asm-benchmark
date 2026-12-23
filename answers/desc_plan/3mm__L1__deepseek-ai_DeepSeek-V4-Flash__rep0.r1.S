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

    # Save pointers in callee-saved regs:
    movq %r9, %r14        # E -> r14
    movq 8(%rsp), %rbx    # A -> rbx
    movq 16(%rsp), %r12   # B -> r12
    movq 24(%rsp), %r13   # F -> r13
    movq 32(%rsp), %r15   # C -> r15
    movq 40(%rsp), %rbp   # D -> rbp
    movq 48(%rsp), %r9    # G -> r9 (will keep in caller-saved, but we don't call anything, so OK)

    # Store sizes on stack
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
    xorl %eax, %eax      # i = 0
.L1_outer:
    cmpq %rdi, %rax
    jge .L1_done

    movq %rbx, %r11      # rowA = A + i*nk*8
    movq 16(%rsp), %rdx
    imulq %rax, %rdx
    shlq $3, %rdx
    addq %rdx, %r11

    movq 8(%rsp), %rsi   # nj
    xorl %ecx, %ecx      # j = 0
.L1_mid:
    cmpq %rsi, %rcx
    jge .L1_next_i

    xorpd %xmm0, %xmm0
    movq %r11, %r8        # pa
    movq %r12, %r9        # pb = B + j*8
    movq %rcx, %rdx
    shlq $3, %rdx
    addq %rdx, %r9

    movq 16(%rsp), %rdx   # nk
.L1_inner:
    cmpq $0, %rdx
    jle .L1_store
    movsd (%r8), %xmm1
    movsd (%r9), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r8
    movq 8(%rsp), %r10
    shlq $3, %r10
    addq %r10, %r9
    decq %rdx
    jmp .L1_inner

.L1_store:
    movq %rax, %rdx
    imulq 8(%rsp), %rdx
    addq %rcx, %rdx
    shlq $3, %rdx
    movq %r14, %r10
    addq %rdx, %r10
    movsd %xmm0, (%r10)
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
    xorl %eax, %eax      # i = 0
.L2_outer:
    cmpq %rdi, %rax
    jge .L2_done

    movq %r15, %r11      # rowC = C + i*nm*8
    movq 32(%rsp), %rdx
    imulq %rax, %rdx
    shlq $3, %rdx
    addq %rdx, %r11

    movq 24(%rsp), %rsi   # nl
    xorl %ecx, %ecx       # j = 0
.L2_mid:
    cmpq %rsi, %rcx
    jge .L2_next_i

    xorpd %xmm0, %xmm0
    movq %r11, %r8        # pc
    movq %rbp, %r9        # pd = D + j*8
    movq %rcx, %rdx
    shlq $3, %rdx
    addq %rdx, %r9

    movq 32(%rsp), %rdx   # nm
.L2_inner:
    cmpq $0, %rdx
    jle .L2_store
    movsd (%r8), %xmm1
    movsd (%r9), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r8
    movq 24(%rsp), %r10
    shlq $3, %r10
    addq %r10, %r9
    decq %rdx
    jmp .L2_inner

.L2_store:
    movq %rax, %rdx
    imulq 24(%rsp), %rdx
    addq %rcx, %rdx
    shlq $3, %rdx
    movq %r13, %r10       # F pointer
    addq %rdx, %r10
    movsd %xmm0, (%r10)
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
    xorl %eax, %eax      # i = 0
.L3_outer:
    cmpq %rdi, %rax
    jge .L3_done

    movq %r14, %r11      # rowE = E + i*nj*8
    movq 8(%rsp), %rdx
    imulq %rax, %rdx
    shlq $3, %rdx
    addq %rdx, %r11

    movq 24(%rsp), %rsi   # nl
    xorl %ecx, %ecx       # j = 0
.L3_mid:
    cmpq %rsi, %rcx
    jge .L3_next_i

    xorpd %xmm0, %xmm0
    movq %r11, %r8        # pe
    movq %r13, %r9        # pf = F + j*8
    movq %rcx, %rdx
    shlq $3, %rdx
    addq %rdx, %r9

    movq 8(%rsp), %rdx    # nj
.L3_inner:
    cmpq $0, %rdx
    jle .L3_store
    movsd (%r8), %xmm1
    movsd (%r9), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %r8
    movq 24(%rsp), %r10
    shlq $3, %r10
    addq %r10, %r9
    decq %rdx
    jmp .L3_inner

.L3_store:
    movq %rax, %rdx
    imulq 24(%rsp), %rdx
    addq %rcx, %rdx
    shlq $3, %rdx
    movq %r9, %r10        # G pointer is in r9
    addq %rdx, %r10
    movsd %xmm0, (%r10)
    incq %rcx
    jmp .L3_mid

.L3_next_i:
    incq %rax
    jmp .L3_outer
.L3_done:

    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
