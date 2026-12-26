    .code64
    .globl bicg
    .type bicg, @function

bicg:
    movq   r10, rdi            # r10 = m
    movq   r11, rsi            # r11 = n
    movq   r12, rdx            # r12 = A
    movq   r13, rcx            # r13 = s
    movq   r14, r8             # r14 = q
    movq   r15, r9             # r15 = p
    movq   rbx, (rsp+8)        # rbx = r

    pushq  rbp
    movq   rbp, rsp
    pushq  rbx
    pushq  r12
    pushq  r13
    pushq  r14
    pushq  r15

    # Phase 1: zero s[0..m-1]
    xorps  xmm0, xmm0
    movq   rcx, r10            # rcx = m (number of doubles to zero)
    movq   rsi, r13            # rsi = s

.L_zero_loop:
    testq  rcx, rcx
    jz     .L_phase2
    movsd  (rsi), xmm0
    addq   rsi, $8
    decq   rcx
    jmp    .L_zero_loop

    # Phase 2: main computation
.L_phase2:
    xorq   rax, rax            # rax = i (row index)

.L_outer:
    cmpq   rax, r11
    jge    .L_done

    # rsi = &A[i][0] = A + i*m*8
    movq   rcx, rax
    imulq  rcx, r10
    lea    rsi, (r12, rcx, 8)

    # xmm2 = r[i]
    movsd  xmm2, (rbx, rax, 8)

    # Initialize dot-product accumulator for q[i]
    xorps  xmm1, xmm1

    # Setup inner loop pointers
    movq   rdx, r15            # rdx = p
    movq   r8,  r13            # r8  = s
    movq   r9,  r10            # r9  = m (iteration count)

.L_inner:
    testq  r9, r9
    jz     .L_inner_done

    # xmm3 = A[i][j], xmm4 = p[j]
    movsd  xmm3, (rsi)
    movsd  xmm4, (rdx)

    # xmm1 += A[i][j] * p[j]
    mulsd  xmm4, xmm3
    addsd  xmm1, xmm4

    # s[j] += r[i] * A[i][j]
    mulsd  xmm3, xmm2
    addsd  xmm3, (r8)
    movsd  (r8), xmm3

    addq   rsi, $8
    addq   rdx, $8
    addq   r8,  $8
    decq   r9
    jmp    .L_inner

.L_inner_done:
    # q[i] = xmm1
    movsd  (r14, rax, 8), xmm1

    incq   rax
    jmp    .L_outer

.L_done:
    popq   r15
    popq   r14
    popq   r13
    popq   r12
    popq   rbx
    popq   rbp
    ret

    .size bicg, (. - bicg)
