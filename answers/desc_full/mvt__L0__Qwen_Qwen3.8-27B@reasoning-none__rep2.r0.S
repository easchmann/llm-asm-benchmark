# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# System V calling convention (x86-64):
#   %rdi = n
#   %rsi = x1
#   %rdx = x2
#   %rcx = y_1
#   %r8  = y_2
#   %r9  = A
#
# The function computes:
#   for i in 0..n-1:
#       for j in 0..n-1:
#           x1[i] += A[i*n + j] * y_1[j]
#   for i in 0..n-1:
#       for j in 0..n-1:
#           x2[i] += A[j*n + i] * y_2[j]
#
# We can rewrite the second loop:
#   x2[i] += sum over j of A[j*n + i] * y_2[j]
# This is equivalent to: x2 = A^T * y_2 (added to existing x2)
#
# And the first loop:
#   x1[i] += sum over j of A[i*n + j] * y_1[j]
# This is: x1 = A * y_1 (added to existing x1)
#
# So we're computing x1 += A*y_1 and x2 += A^T*y_2.

    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    # y_2 and A need to be saved too. Let's use rbp for y_2.
    movq    %r8, %rbp       # rbp = y_2
    # A is in %r9, let's save it somewhere. We'll recompute or save.
    # Actually let's be more careful.

    # Let me redo this. We have:
    # %rdi = n -> save to %r12
    # %rsi = x1 -> save to %r13
    # %rdx = x2 -> save to %r14
    # %rcx = y_1 -> save to %r15
    # %r8  = y_2 -> save to %rbp
    # %r9  = A   -> we need to save this too. Use %r12? No, r12 is n.
    # Let me reorganize.

    # Actually, let me just save everything to the stack or use more registers.
    # Available callee-saved: rbp, r12, r13, r14, r15
    # We have 6 values to save: n, x1, x2, y_1, y_2, A
    # Let me save one on the stack.

    # Let me redo:
    # rbp = y_2
    # r12 = n
    # r13 = x1
    # r14 = x2
    # r15 = y_1
    # Stack: A

    movq    %r9, -8(%rbp)   # save A on stack, using rbp as base after push
    
    # Wait, rbp was just pushed, so the top of stack is the old rbp.
    # Let me be more careful.

    # Let me restart with a cleaner approach.

    # Actually, I already pushed rbp, r12, r13, r14, r15.
    # The stack now has: [saved rbp, saved r12, saved r13, saved r14, saved r15, ret_addr]
    # %rsp points to the saved r15 (top of what we pushed).

    # Let me re-save:
    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # x1
    movq    %rdx, %r14      # x2
    movq    %rcx, %r15      # y_1
    movq    %r8, %rbp       # y_2
    # A in %r9, save it. We'll use r12 for n, so let's just keep A in a local.
    # Actually, we can save A on the stack.
    movq    %r9, -8(%rsp)   # save A on stack

    # Now:
    # %r12 = n
    # %r13 = x1
    # %r14 = x2
    # %r15 = y_1
    # %rbp = y_2
    # -8(%rsp) = A

    # First part: x1 += A * y_1
    # for i = 0; i < n; i++:
    #   x1[i] += sum_{j=0}^{n-1} A[i*n+j] * y_1[j]

    movq    $0, %rax        # i = 0
    .Lx1_loop_start:
    cmpq    %rax, %r12
    jge     .Lx1_done

    # Compute dot product of row i of A with y_1
    # acc = 0
    xorpd   %xmm0, %xmm0

    movq    %r12, %rcx      # j = 0
    .Lx1_inner:
    cmpq    %r12, %rcx
    jge     .Lx1_inner_done

    # j = %rcx, i = %rax
    # index = i*n + j = rax * r12 + rcx
    movq    %rax, %rdx
    imulq   %r12, %rdx
    addq    %rcx, %rdx      # rdx = i*n + j

    # load A[i*n+j]
    movq    -8(%rsp), %rdi  # A
    leaq    (%rdi, %rdx, 8), %rdi  # &A[i*n+j]
    movsd   (%rdi), %xmm1

    # load y_1[j]
    leaq    (%r15, %rcx, 8), %rdi  # &y_1[j]
    movsd   (%rdi), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Lx1_inner

    .Lx1_inner_done:
    # x1[i] += acc
    leaq    (%r13, %rax, 8), %rdi  # &x1[i]
    movsd   (%rdi), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdi)

    incq    %rax
    jmp     .Lx1_loop_start

    .Lx1_done:

    # Second part: x2 += A^T * y_2
    # for i = 0; i < n; i++:
    #   x2[i] += sum_{j=0}^{n-1} A[j*n+i] * y_2[j]

    movq    $0, %rax        # i = 0
    .Lx2_loop_start:
    cmpq    %rax, %r12
    jge     .Lx2_done

    # acc = 0
    xorpd   %xmm0, %xmm0

    movq    $0, %rcx        # j = 0
    .Lx2_inner:
    cmpq    %r12, %rcx
    jge     .Lx2_inner_done

    # j = %rcx, i = %rax
    # index = j*n + i = rcx * r12 + rax
    movq    %rcx, %rdx
    imulq   %r12, %rdx
    addq    %rax, %rdx      # rdx = j*n + i

    # load A[j*n+i]
    movq    -8(%rsp), %rdi  # A
    leaq    (%rdi, %rdx, 8), %rdi  # &A[j*n+i]
    movsd   (%rdi), %xmm1

    # load y_2[j]
    leaq    (%rbp, %rcx, 8), %rdi  # &y_2[j]
    movsd   (%rdi), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Lx2_inner

    .Lx2_inner_done:
    # x2[i] += acc
    leaq    (%r14, %rax, 8), %rdi  # &x2[i]
    movsd   (%rdi), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdi)

    incq    %rax
    jmp     .Lx2_loop_start

    .Lx2_done:

    # Restore and return
    addq    $8, %rsp        # pop saved A
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size mvt, .-mvt
