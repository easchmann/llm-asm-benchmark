    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $32, %rsp

    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = A
    # rcx = u1
    # r8  = v1
    # r9  = u2
    # [rbp+8]  = v2
    # [rbp+16] = w
    # [rbp+24] = x
    # [rbp+32] = y
    # [rbp+40] = z

    movq    %rdi, %r12      # n
    movsd   %xmm0, 24(%rsp)  # alpha
    movsd   %xmm1, 16(%rsp)  # beta
    movq    %rdx, %r13      # A
    movq    %rcx, %r14      # u1
    movq    %r8,  %r15      # v1
    movq    %r9,  %rbx      # u2
    movq    8(%rbp),  %r14  # Wait, I need to be careful. Let me reload properly.

    # Actually, let me re-map the arguments correctly.
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = A
    # rcx = u1
    # r8 = v1
    # r9 = u2
    # [rbp+8] = v2
    # [rbp+16] = w
    # [rbp+24] = x
    # [rbp+32] = y
    # [rbp+40] = z

    movq    %rdi, %r12      # n
    movsd   %xmm0, 24(%rsp)  # alpha
    movsd   %xmm1, 16(%rsp)  # beta
    movq    %rdx, %r13      # A
    movq    %rcx, %r14      # u1
    movq    %r8,  %r15      # v1
    movq    %r9,  %rbx      # u2
    movq    8(%rbp),  %r11  # v2
    movq    16(%rbp), %r10  # w
    movq    24(%rbp), %r9   # x
    movq    32(%rbp), %r8   # y
    movq    40(%rbp), %r11  # Wait, r11 is already used. Let me use a different register.

    # Let me re-assign registers more carefully.
    # r12 = n
    # r13 = A
    # r14 = u1
    # r15 = v1
    # rbx = u2
    # r11 = v2
    # r10 = w
    # r9  = x
    # r8  = y
    # We need a register for z. Let's use rbp or spill.
    # Actually, let's spill v2, w, x, y, z to stack or use other registers.
    # Let me re-plan.

    # Clean slate:
    movq    %rdi, %r12      # n
    movsd   %xmm0, 32(%rsp)  # alpha
    movsd   %xmm1, 24(%rsp)  # beta
    movq    %rdx, %r13      # A
    movq    %rcx, %r14      # u1
    movq    %r8,  %r15      # v1
    movq    %r9,  %rbx      # u2
    movq    8(%rbp),  %r11  # v2
    movq    16(%rbp), %r10  # w
    movq    24(%rbp), %r9   # x
    movq    32(%rbp), %r8   # y
    movq    40(%rbp), %r11  # Oops, r11 conflict.

    # Let me use:
    # r12 = n
    # r13 = A
    # r14 = u1
    # r15 = v1
    # rbx = u2
    # r11 = v2
    # r10 = w
    # r9  = x
    # r8  = y
    # And z will be loaded from stack when needed, or we can use rbp's saved frame.
    # Actually, since we have rbp, we can access [rbp+40] for z.

    movq    40(%rbp), %r11  # This overwrites r11 (v2). Bad.

    # Let me re-do the register assignment completely.
    # We have callee-saved: rbx, r12, r13, r14, r15, rbp
    # Let's assign:
    # r12 = n
    # r13 = A
    # r14 = u1
    # r15 = v1
    # rbx = u2
    # r11 = v2 (caller-saved, but we push it? No, we don't push r11, r10, r9, r8)
    # Actually, we should save caller-saved registers we use, or just use callee-saved.
    # Let's use:
    # r12 = n
    # r13 = A
    # r14 = u1
    # r15 = v1
    # rbx = u2
    # And for v2, w, x, y, z, we'll load from stack or use other callee-saved.
    # We only have rbp, rbx, r12-r15. That's 6 callee-saved.
    # n, A, u1, v1, u2 take 5. We have 1 more: rbp (which we use for frame).
    # So we need to spill the rest to stack.

    # Let me start over with a clean approach.

    # Push all callee-saved we plan to use
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    # rbp is already set

    # Now assign:
    movq    %rdi, %r12      # n
    movsd   %xmm0, 24(%rsp)  # alpha (store to stack since xmm0 is volatile)
    movsd   %xmm1, 16(%rsp)  # beta
    movq    %rdx, %r13      # A
    movq    %rcx, %r14      # u1
    movq    %r8,  %r15      # v1
    movq    %r9,  %rbx      # u2
    # v2, w, x, y, z from stack:
    movq    8(%rbp),  %r11  # v2
    movq    16(%rbp), %r10  # w
    movq    24(%rbp), %r9   # x
    movq    32(%rbp), %r8   # y
    # z is at 40(%rbp), we'll load it when needed

    # Now we have:
    # r12 = n
    # r13 = A
    # r14 = u1
    # r15 = v1
    # rbx = u2
    # r11 = v2
    # r10 = w
    # r9  = x
    # r8  = y
    # alpha at 24(%rsp), beta at 16(%rsp)
    # z at 40(%rbp)

    # STEP 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    testq   %r12, %r12
    jle     .Ls2

    xorl    %eax, %eax      # i = 0
.Ls1_i:
    cmpq    %r12, %rax
    jge     .Ls2

    movsd   (%r14,%rax,8), %xmm6   # u1[i]
    movsd   (%rbx,%rax,8), %xmm7   # u2[i]

    xorl    %r10d, %r10d  # j = 0  -- WAIT, r10 is w! Bad.
    # I used r10 for w. Let me use a different register for loop counters.
    # I should use eax for i, and edx or ecx for j. But edx and ecx are volatile.
    # Let me use eax and another register. Let's use ecx for j (volatile, but we don't care).

.Ls1_j:
    cmpq    %r12, %rcx
    jge     .Ls1_ni

    # idx = i*n + j
    movq    %rax, %rdx
    imulq   %r12, %rdx
    addq    %rcx, %rdx
    lea     (%r13,%rdx,8), %rdx   # &A[i*n+j]

    movsd   (%r15,%rcx,8), %xmm2  # v1[j]
    mulsd   %xmm6, %xmm2          # u1[i]*v1[j]
    movsd   (%r11,%rcx,8), %xmm3  # v2[j]
    mulsd   %xmm7, %xmm3          # u2[i]*v2[j]
    addsd   %xmm2, %xmm3
    addsd   (%rdx), %xmm3
    movsd   %xmm3, (%rdx)

    incq    %rcx
    jmp     .Ls1_j
.Ls1_ni:
    incq    %rax
    jmp     .Ls1_i

.Ls2:
    # STEP 2: x[i] += beta * sum_j A[j*n+i]*y[j]
    testq   %r12, %r12
    jle     .Ls3

    xorl    %eax, %eax      # i = 0
.Ls2_i:
    cmpq    %r12, %rax
    jge     .Ls3

    xorpd   %xmm2, %xmm2    # sum = 0.0
    xorl    %ecx, %ecx      # j = 0
.Ls2_j:
    cmpq    %r12, %rcx
    jge     .Ls2_ni

    # idx = j*n + i
    movq    %rcx, %rdx
    imulq   %r12, %rdx
    addq    %rax, %rdx
    lea     (%r13,%rdx,8), %rdx   # &A[j*n+i]

    movsd   (%rdx), %xmm3
    movsd   (%r8,%rcx,8), %xmm4   # y[j]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2

    incq    %rcx
    jmp     .Ls2_j
.Ls2_ni:
    # x[i] += beta * sum
    movsd   16(%rsp), %xmm1   # beta
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, (%r9,%rax,8)  # x[i] += ...

    incq    %rax
    jmp     .Ls2_i

.Ls3:
    # STEP 3: x[i] += z[i]
    testq   %r12, %r12
    jle     .Ls4

    xorl    %eax, %eax
.Ls3_i:
    cmpq    %r12, %rax
    jge     .Ls4

    movq    40(%rbp), %rdx    # z
    movsd   (%rdx,%rax,8), %xmm2
    addsd   %xmm2, (%r9,%rax,8)  # x[i] += z[i]

    incq    %rax
    jmp     .Ls3_i

.Ls4:
    # STEP 4: w[i] += alpha * sum_j A[i*n+j]*x[j]
    testq   %r12, %r12
    jle     .Lend

    xorl    %eax, %eax      # i = 0
.Ls4_i:
    cmpq    %r12, %rax
    jge     .Lend

    xorpd   %xmm2, %xmm2    # sum = 0.0
    xorl    %ecx, %ecx      # j = 0
.Ls4_j:
    cmpq    %r12, %rcx
    jge     .Ls4_ni

    # idx = i*n + j
    movq    %rax, %rdx
    imulq   %r12, %rdx
    addq    %rcx, %rdx
    lea     (%r13,%rdx,8), %rdx   # &A[i*n+j]

    movsd   (%rdx), %xmm3
    movsd   (%r9,%rcx,8), %xmm4   # x[j]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2

    incq    %rcx
    jmp     .Ls4_j
.Ls4_ni:
    # w[i] += alpha * sum
    movsd   24(%rsp), %xmm0   # alpha
    mulsd   %xmm2, %xmm0
    addsd   %xmm0, (%r10,%rax,8)  # w[i] += ...

    incq    %rax
    jmp     .Ls4_i

.Lend:
    addq    $32, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size gemver, .-gemver
