.text
.globl bicg
.type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r at 8(%rsp)

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved regs
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %rbx        # s
    movq    %r8,  %r15        # q
    movq    %r9,  %rbp        # p (reuse rbp, but save old rbp first)
    movq    16(%rbp), %r11    # r — but rbp got overwritten! Must fix below.

    # Actually let's redo cleanly: rbp is now the saved p pointer.
    # The original r pointer is at 8 + 48 = 56 bytes above current rsp.
    # Current rsp after 6 pushes = entry_rsp - 48.
    # r is at entry_rsp+8 = rsp + 56.
    movq    56(%rsp), %r11    # r pointer

    # Now stack layout: [r] at (%rsp), [p] at 8(%rsp) after pushes
    # But we already overwrote rbp with p. That's fine; we saved p there.
    # We still need p for loops, but it's in rbp now.

    # ---- Compute q = A * p ----
    xorl    %r8d, %r8d        # i = 0
.L_q_outer:
    cmpq    %r13, %r8
    jge     .L_q_done

    # row offset = i*m
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %rsi   # &A[i][0]

    # p is in rbp
    movq    %rbp, %r10
    pxor    %xmm0, %xmm0
    movq    %r12, %r9         # j = m
.L_q_inner:
    testq   %r9, %r9
    jle     .L_q_inner_done
    movsd   (%rsi), %xmm1
    mulsd   (%r10), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %r10
    decq    %r9
    jmp     .L_q_inner
.L_q_inner_done:
    movsd   %xmm0, (%r15,%r8,8)
    incq    %r8
    jmp     .L_q_outer
.L_q_done:

    # ---- Compute s = A^T * r ----
    # r pointer is in r11
    xorl    %r9d, %r9d        # j = 0
.L_s_outer:
    cmpq    %r12, %r9
    jge     .L_s_done

    movq    %r11, %r10        # r pointer
    pxor    %xmm0, %xmm0
    xorl    %r8d, %r8d        # i = 0
.L_s_inner:
    cmpq    %r13, %r8
    jge     .L_s_inner_done

    # A[i*m + j]
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    movsd   (%r14,%rax,8), %xmm1
    mulsd   (%r10), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r10
    incq    %r8
    jmp     .L_s_inner
.L_s_inner_done:
    movsd   %xmm0, (%rbx,%r9,8)
    incq    %r9
    jmp     .L_s_outer
.L_s_done:

    # Restore and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
