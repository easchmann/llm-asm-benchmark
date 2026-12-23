.globl bicg
.type bicg, @function
bicg:
    /* Load 7th argument r from stack (before any pushes) */
    mov r10, [rsp+8]

    /* Save callee-saved registers */
    push r12
    push r13
    push r14
    push r15

    /* Arguments:
       rdi = m
       rsi = n
       rdx = A
       rcx = s
       r8  = q
       r9  = p
       r10 = r
    */

    /* Save row count */
    mov r11, rsi

    /* Compute m_vec = m / 4, m_rem = m % 4 */
    mov rax, rdi
    shr rax, 2
    mov r12, rax          /* r12 = m_vec */
    mov rax, rdi
    and rax, 3
    mov r15, rax          /* r15 = m_rem */

    /* Zero s array (length m) */
    vxorpd ymm0, ymm0, ymm0
    /* Vector zeroing */
    mov rax, r12
    test rax, rax
    jz .zero_rem
    xor rsi, rsi
.zero_vec_loop:
    vmovupd [rcx + rsi], ymm0
    add rsi, 32
    dec rax
    jnz .zero_vec_loop
.zero_rem:
    /* Scalar remainder zeroing */
    mov rax, r15
    test rax, rax
    jz .zero_done
.zero_rem_loop:
    vmovsd [rcx + rsi], xmm0
    add rsi, 8
    dec rax
    jnz .zero_rem_loop
.zero_done:

    /* Initialize pointers */
    mov r13, rdx          /* row_ptr = A */
    mov r14, r10          /* r_ptr = r */
    /* r8 is q_ptr, will increment */

    /* Main row loop */
    test r11, r11
    jz .row_loop_end
.row_loop:
    /* Load r_i and broadcast to ymm0 */
    vmovsd xmm0, [r14]
    vbroadcastsd ymm0, xmm0

    /* Initialize q_i accumulator (vector) */
    vxorpd ymm1, ymm1, ymm1

    /* Vector column loop */
    mov rax, r12          /* rax = m_vec */
    test rax, rax
    jz .vec_done
    xor rsi, rsi          /* byte offset */
.vec_loop:
    vmovupd ymm2, [r13 + rsi]   /* A chunk */
    vmovupd ymm3, [r9 + rsi]    /* p chunk */
    vmulpd ymm4, ymm2, ymm3
    vaddpd ymm1, ymm1, ymm4     /* accumulate q_i */

    vmovupd ymm5, [rcx + rsi]   /* s chunk */
    vmulpd ymm4, ymm2, ymm0     /* A * r_i */
    vaddpd ymm5, ymm5, ymm4
    vmovupd [rcx + rsi], ymm5

    add rsi, 32
    dec rax
    jnz .vec_loop

.vec_done:
    /* Reduce ymm1 to scalar in xmm1 */
    vhaddpd ymm1, ymm1, ymm1
    vhaddpd ymm1, ymm1, ymm1

    /* Remainder column loop */
    mov rax, r15          /* m_rem */
    test rax, rax
    jz .store_q
.rem_loop:
    vmovsd xmm2, [r13 + rsi]   /* A_ij */
    vmovsd xmm3, [r9 + rsi]    /* p_j */
    vmulsd xmm4, xmm2, xmm3
    vaddsd xmm1, xmm1, xmm4    /* accumulate q_i */

    vmovsd xmm5, [rcx + rsi]   /* s_j */
    vmulsd xmm4, xmm2, xmm0    /* A_ij * r_i (xmm0 low 64 bits) */
    vaddsd xmm5, xmm5, xmm4
    vmovsd [rcx + rsi], xmm5

    add rsi, 8
    dec rax
    jnz .rem_loop

.store_q:
    /* Store q_i */
    vmovsd [r8], xmm1
    add r8, 8

    /* Advance to next row */
    lea r13, [r13 + rdi*8]   /* row_ptr += m*8 */
    add r14, 8               /* r_ptr += 8 */

    dec r11
    jnz .row_loop

.row_loop_end:
    /* Restore callee-saved registers */
    pop r15
    pop r14
    pop r13
    pop r12
    ret

.size bicg, .-bicg
