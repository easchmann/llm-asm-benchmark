.code64
.globl bicg
.type bicg, @function

bicg:
    movq   r10, rdi
    movq   r11, rsi
    movq   r12, rdx
    movq   r13, rcx
    movq   r14, r8
    movq   r15, r9
    movq   rbx, [rsp+8]

    pushq  rbp
    movq   rbp, rsp
    pushq  rbx
    pushq  r12
    pushq  r13
    pushq  r14
    pushq  r15

    # Phase 1: zero s[0..m-1]
    movq   rax, r10
    shrq   rax, $1
    movq   rcx, r10
    andq   rcx, $1

    xorps  xmm0, xmm0
    movq   rsi, r13

.L_zero_vec:
    testq  rax, rax
    jz     .L_zero_tail
    movups xmm0, (rsi)
    addq   rsi, $16
    decq   rax
    jmp    .L_zero_vec

.L_zero_tail:
    testq  rcx, rcx
    jz     .L_phase2
.L_zero_tail_loop:
    movq   (rsi), xmm0
    addq   rsi, $8
    decq   rcx
    jnz    .L_zero_tail_loop

.L_phase2:
    xorq   rax, rax

.L_outer:
    cmpq   rax, r11
    jge    .L_done

    # rsi = &A[i][0]
    movq   rcx, rax
    imulq  rcx, r10
    lea    rsi, [r12 + rcx*8]

    # xmm2 = r[i]
    movsd  xmm2, (rbx, rax*8)

    # Initialize dot-product accumulator
    xorps  xmm1, xmm1

    # Setup inner loop pointers
    movq   rdx, r15
    movq   r8,  r13
    movq   r9,  r10

.L_inner:
    testq  r9, r9
    jz     .L_inner_done

    movsd  xmm3, (rsi)
    movsd  xmm4, (rdx)
    mulsd  xmm4, xmm3
    addsd  xmm1, xmm4

    mulsd  xmm3, xmm2
    addsd  xmm3, (r8)
    movsd  (r8), xmm3

    addq   rsi, $8
    addq   rdx, $8
    addq   r8,  $8
    decq   r9
    jmp    .L_inner

.L_inner_done:
    # Store q[i]
    movsd  (r14, rax*8), xmm1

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
