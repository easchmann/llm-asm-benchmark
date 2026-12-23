.code64
.globl bicg
.type bicg, @function

bicg:
    movq   %rdi, %r10            # r10 = m
    movq   %rsi, %r11            # r11 = n
    movq   %rdx, %r12            # r12 = A
    movq   %rcx, %r13            # r13 = s
    movq   %r8,  %r14            # r14 = q
    movq   %r9,  %r15            # r15 = p
    movq   8(%rsp), %rbx         # rbx = r (7th arg on stack)

    pushq  %rbp
    movq   %rsp, %rbp
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    # Phase 1: zero s[0..m-1]
    xorps  %xmm0, %xmm0
    movq   %r10, %rcx            # rcx = m
    movq   %r13, %rsi            # rsi = s

.L_zero_loop:
    testq  %rcx, %rcx
    jz     .L_phase2
    movsd  %xmm0, (%rsi)
    addq   $8, %rsi
    decq   %rcx
    jmp    .L_zero_loop

    # Phase 2: main computation
.L_phase2:
    xorq   %rax, %rax            # rax = i (row index)

.L_outer:
    cmpq   %rax, %r11
    jge    .L_done

    # rsi = &A[i][0] = A + i*m*8
    movq   %rax, %rcx
    imulq  %r10, %rcx
    lea    (%r12, %rcx, 8), %rsi

    # xmm2 = r[i]
    movsd  (%rbx, %rax, 8), %xmm2

    # Initialize dot-product accumulator for q[i]
    xorps  %xmm1, %xmm1

    # Setup inner loop pointers
    movq   %r15, %rdx            # rdx = p
    movq   %r13, %r8             # r8  = s
    movq   %r10, %r9             # r9  = m (iteration count)

.L_inner:
    testq  %r9, %r9
    jz     .L_inner_done

    # xmm3 = A[i][j], xmm4 = p[j]
    movsd  (%rsi), %xmm3
    movsd  (%rdx), %xmm4

    # xmm1 += A[i][j] * p[j]
    mulsd  %xmm3, %xmm4
    addsd  %xmm4, %xmm1

    # s[j] += r[i] * A[i][j]
    mulsd  %xmm2, %xmm3
    addsd  (%r8), %xmm3
    movsd  %xmm3, (%r8)

    addq   $8, %rsi
    addq   $8, %rdx
    addq   $8, %r8
    decq   %r9
    jmp    .L_inner

.L_inner_done:
    # q[i] = xmm1
    movsd  %xmm1, (%r14, %rax, 8)

    incq   %rax
    jmp    .L_outer

.L_done:
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

.size bicg, (. - bicg)
