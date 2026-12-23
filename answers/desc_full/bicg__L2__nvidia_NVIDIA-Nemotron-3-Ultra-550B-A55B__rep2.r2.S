.globl bicg
.type bicg, @function
bicg:
    /* Load 7th argument r from stack (8(%rsp) because return address at 0(%rsp)) */
    movq 8(%rsp), %r10

    /* Save callee-saved registers */
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments:
       %rdi = m
       %rsi = n
       %rdx = A
       %rcx = s
       %r8  = q
       %r9  = p
       %r10 = r
    */

    /* Save row count n */
    movq %rsi, %r11

    /* Compute m_vec = m / 4, m_rem = m % 4 */
    movq %rdi, %rax
    shrq $2, %rax
    movq %rax, %r12          /* r12 = m_vec */
    movq %rdi, %rax
    andq $3, %rax
    movq %rax, %r15          /* r15 = m_rem */

    /* Zero s array (length m) */
    vxorpd %ymm0, %ymm0, %ymm0

    /* Vector zeroing */
    movq %r12, %rax
    testq %rax, %rax
    jz .zero_rem
    xorq %rsi, %rsi
.zero_vec_loop:
    vmovupd %ymm0, (%rcx, %rsi)
    addq $32, %rsi
    decq %rax
    jnz .zero_vec_loop

.zero_rem:
    /* Scalar remainder zeroing */
    movq %r15, %rax
    testq %rax, %rax
    jz .zero_done
.zero_rem_loop:
    vmovsd %xmm0, (%rcx, %rsi)
    addq $8, %rsi
    decq %rax
    jnz .zero_rem_loop

.zero_done:

    /* Initialize pointers */
    movq %rdx, %r13          /* row_ptr = A */
    movq %r10, %r14          /* r_ptr = r */
    /* %r8 is q_ptr */

    /* Main row loop */
    testq %r11, %r11
    jz .row_loop_end

.row_loop:
    /* Load r_i and broadcast to ymm0 */
    vmovsd (%r14), %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Initialize q_i accumulator */
    vxorpd %ymm1, %ymm1, %ymm1

    /* Vector column loop */
    movq %r12, %rax
    testq %rax, %rax
    jz .vec_done
    xorq %rsi, %rsi
.vec_loop:
    vmovupd (%r13, %rsi), %ymm2   /* A chunk */
    vmovupd (%r9, %rsi), %ymm3    /* p chunk */
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1    /* accumulate q_i */

    vmovupd (%rcx, %rsi), %ymm5   /* s chunk */
    vmulpd %ymm2, %ymm0, %ymm4    /* A * r_i */
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx, %rsi)

    addq $32, %rsi
    decq %rax
    jnz .vec_loop

.vec_done:
    /* Reduce ymm1 to scalar in xmm1 */
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1

    /* Remainder column loop */
    movq %r15, %rax
    testq %rax, %rax
    jz .store_q
.rem_loop:
    vmovsd (%r13, %rsi), %xmm2
    vmovsd (%r9, %rsi), %xmm3
    vmulsd %xmm2, %xmm3, %xmm4
    vaddsd %xmm4, %xmm1, %xmm1

    vmovsd (%rcx, %rsi), %xmm5
    vmulsd %xmm2, %xmm0, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%rcx, %rsi)

    addq $8, %rsi
    decq %rax
    jnz .rem_loop

.store_q:
    /* Store q_i */
    vmovsd %xmm1, (%r8)
    addq $8, %r8

    /* Advance to next row */
    leaq (%r13, %rdi, 8), %r13
    addq $8, %r14

    decq %r11
    jnz .row_loop

.row_loop_end:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    retq

.size bicg, .-bicg
