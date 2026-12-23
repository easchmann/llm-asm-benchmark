.section .text
.global bicg
.type bicg, @function
.align 16

bicg:
    /* Load 7th argument (r) before pushing callee-saved registers */
    mov r10, [rsp + 8]        /* r */

    /* Save callee-saved registers */
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    /* Assign arguments to callee-saved registers */
    mov rbx, rdi              /* m */
    mov rbp, rsi              /* n */
    mov r12, rdx              /* A */
    mov r13, rcx              /* s */
    mov r14, r8               /* q */
    mov r15, r9               /* p */

    /* Precompute constants */
    lea r11, [rbx * 8]        /* row stride in bytes (m * 8) */
    mov r8, rbx
    and r8, -8                /* limit8 = m & -8 */
    mov r9, rbx
    and r9, -4                /* limit4 = m & -4 */

    /* Initialize row pointer */
    mov rsi, r12              /* current row = A */
    xor rax, rax              /* row index i = 0 */

.row_loop:
    cmp rax, rbp
    jge .row_loop_end

    /* Load r[i] and broadcast to ymm0, also keep in xmm7 for scalar */
    vmovsd xmm7, [r10 + rax * 8]
    vbroadcastsd ymm0, xmm7

    /* Initialize q vector accumulator (ymm1) and scalar accumulator (xmm6) */
    vxorpd ymm1, ymm1, ymm1
    vxorpd xmm6, xmm6, xmm6

    /* Column index */
    xor rcx, rcx

    /* Vector loop: process 8 elements per iteration */
    cmp rcx, r8
    jge .col_loop4

.col_loop8:
    /* First 4 elements */
    vmovupd ymm2, [rsi + rcx * 8]          /* A1 */
    vmovupd ymm3, [r15 + rcx * 8]          /* p1 */
    vmulpd ymm4, ymm2, ymm3                /* A1 * p1 */
    vaddpd ymm1, ymm1, ymm4                /* accumulate q */

    /* Second 4 elements */
    vmovupd ymm5, [rsi + rcx * 8 + 32]     /* A2 */
    vmovupd ymm6, [r15 + rcx * 8 + 32]     /* p2 */
    vmulpd ymm7, ymm5, ymm6                /* A2 * p2 */
    vaddpd ymm1, ymm1, ymm7                /* accumulate q */

    /* Update s for first 4 elements */
    vmulpd ymm4, ymm2, ymm0                /* A1 * r_i */
    vmovupd ymm8, [r13 + rcx * 8]
    vaddpd ymm8, ymm8, ymm4
    vmovupd [r13 + rcx * 8], ymm8

    /* Update s for second 4 elements */
    vmulpd ymm7, ymm5, ymm0                /* A2 * r_i */
    vmovupd ymm8, [r13 + rcx * 8 + 32]
    vaddpd ymm8, ymm8, ymm7
    vmovupd [r13 + rcx * 8 + 32], ymm8

    add rcx, 8
    cmp rcx, r8
    jl .col_loop8

    /* Vector loop: process 4 elements per iteration */
.col_loop4:
    cmp rcx, r9
    jge .col_scalar

    vmovupd ymm2, [rsi + rcx * 8]          /* A chunk */
    vmovupd ymm3, [r15 + rcx * 8]          /* p chunk */
    vmulpd ymm4, ymm2, ymm3                /* A * p */
    vaddpd ymm1, ymm1, ymm4                /* accumulate q */

    vmulpd ymm4, ymm2, ymm0                /* A * r_i */
    vmovupd ymm8, [r13 + rcx * 8]
    vaddpd ymm8, ymm8, ymm4
    vmovupd [r13 + rcx * 8], ymm8

    add rcx, 4
    jmp .col_loop4

    /* Scalar loop for remainder */
.col_scalar:
    cmp rcx, rbx
    jge .col_done

    /* q scalar accumulation */
    movsd xmm2, [rsi + rcx * 8]
    mulsd xmm2, [r15 + rcx * 8]
    addsd xmm6, xmm2

    /* s scalar update */
    movsd xmm2, [rsi + rcx * 8]
    mulsd xmm2, xmm7
    addsd xmm2, [r13 + rcx * 8]
    movsd [r13 + rcx * 8], xmm2

    inc rcx
    jmp .col_scalar

.col_done:
    /* Horizontal sum of ymm1 (4 doubles) */
    vextractf128 xmm2, ymm1, 1
    vaddpd xmm1, xmm1, xmm2
    vhaddpd xmm1, xmm1, xmm1
    /* Add scalar remainder */
    addsd xmm1, xmm6
    /* Store q[i] */
    movsd [r14 + rax * 8], xmm1

    /* Advance to next row */
    inc rax
    add rsi, r11
    jmp .row_loop

.row_loop_end:
    /* Restore callee-saved registers */
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

.size bicg, .-bicg
