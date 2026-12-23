    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # s
    movq    40(%rsp), %r11  # r (stack argument)
    # %r8 = q, %r9 = p (caller-saved, still valid)

    # Phase 1: s = A^T * r
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    # We'll use scalar loops for simplicity and correctness
    xorq    %rax, %rax      # j = 0

.Ls_outer:
    cmpq    %r12, %rax
    jae     .Ls_done
    xorps   %xmm0, %xmm0    # accumulator for s[j]

    xorq    %rcx, %rcx      # i = 0
.Ls_inner:
    cmpq    %r13, %rcx
    jae     .Ls_store
    imulq   %r12, %rcx, %rdx
    addq    %rax, %rdx
    vmovsd  %xmm1, (%r14, %rdx, 8)   # A[i*m + j]
    vmovsd  %xmm2, (%r11, %rcx, 8)   # r[i]
    vmulsd  %xmm2, %xmm1, %xmm1
    addsd   %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Ls_inner

.Ls_store:
    movsd   %xmm0, (%r15, %rax, 8)   # s[j]
    incq    %rax
    jmp     .Ls_outer

.Ls_done:
    # Phase 2: q = A * p
    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    xorq    %rax, %rax      # i = 0

.Lq_outer:
    cmpq    %r13, %rax
    jae     .Lq_done
    xorps   %xmm0, %xmm0    # accumulator for q[i]

    imulq   %r12, %rax, %rdx  # i*m (row offset)
    xorq    %rcx, %rcx      # j = 0
.Lq_inner:
    cmpq    %r12, %rcx
    jae     .Lq_store
    leaq    (%rdx, %rcx), %r11  # i*m + j
    vmovsd  %xmm1, (%r14, %r11, 8)  # A[i*m + j]
    vmovsd  %xmm2, (%r9, %rcx, 8)   # p[j]
    vmulsd  %xmm2, %xmm1, %xmm1
    addsd   %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lq_inner

.Lq_store:
    movsd   %xmm0, (%r8, %rax, 8)   # q[i]
    incq    %rax
    jmp     .Lq_outer

.Lq_done:
    vzeroall
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size bicg, .-bicg
