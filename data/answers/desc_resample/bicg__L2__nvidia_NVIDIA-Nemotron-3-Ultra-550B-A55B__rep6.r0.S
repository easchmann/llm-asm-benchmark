.text
.globl bicg
.type bicg, @function
bicg:
    /* Load 7th argument (r) from stack */
    mov     r10, 8(%rsp)

    /* Save callee-saved registers */
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15

    /* Register assignment:
       rbx = m
       r12 = n (loop counter)
       r13 = A (base)
       r14 = p (base)
       r15 = s (base)
       r10 = r (pointer, advances)
       r8  = q (pointer, advances)
       r9  = m * 8 (row stride in bytes)
       r11 = current row pointer (A + i * m * 8)
    */
    mov     rbx, rdi          /* m */
    mov     r12, rsi          /* n */
    mov     r13, rdx          /* A */
    mov     r15, rcx          /* s */
    mov     r14, r9           /* p */
    /* r10 already holds r */
    /* r8 already holds q */

    lea     r9, [rbx*8]       /* m * 8 */

    /* Zero s vector (length m) */
    vxorpd  ymm0, ymm0, ymm0
    xor     rax, rax
    mov     rcx, rbx
    shr     rcx, 2            /* m / 4 */
    test    rcx, rcx
    jz      .zero_scalar
.zero_vec_loop:
    vmovupd [r15 + rax*8], ymm0
    add     rax, 4
    dec     rcx
    jnz     .zero_vec_loop
.zero_scalar:
    mov     rcx, rbx
    and     rcx, 3            /* m % 4 */
    test    rcx, rcx
    jz      .zero_done
.zero_scalar_loop:
    mov     qword [r15 + rax*8], 0
    inc     rax
    dec     rcx
    jnz     .zero_scalar_loop
.zero_done:

    /* Initialize current row pointer */
    mov     r11, r13          /* r11 = A */

    /* Outer loop over rows (i = 0 .. n-1) */
.outer_loop:
    /* ---- Compute q[i] = dot(row_i, p) ---- */
    vxorpd  ymm1, ymm1, ymm1   /* vector accumulator */
    vxorpd  xmm0, xmm0, xmm0   /* scalar accumulator */

    mov     rdx, r14          /* p pointer */
    mov     rsi, r11          /* row pointer */
    mov     rcx, rbx
    shr     rcx, 2
    test    rcx, rcx
    jz      .dot_scalar
.dot_vec_loop:
    vmovupd ymm2, [rdx]
    vmovupd ymm3, [rsi]
    vfmadd231pd ymm1, ymm2, ymm3   /* ymm1 += ymm2 * ymm3 */
    add     rdx, 32
    add     rsi, 32
    dec     rcx
    jnz     .dot_vec_loop
.dot_scalar:
    mov     rcx, rbx
    and     rcx, 3
    test    rcx, rcx
    jz      .dot_hsum
.dot_scalar_loop:
    vmovsd  xmm2, [rdx]
    vmovsd  xmm3, [rsi]
    vmulsd  xmm2, xmm2, xmm3
    vaddsd  xmm0, xmm0, xmm2
    add     rdx, 8
    add     rsi, 8
    dec     rcx
    jnz     .dot_scalar_loop
.dot_hsum:
    /* Horizontal sum of ymm1 (4 doubles) */
    vextractf128 xmm2, ymm1, 1
    vaddpd  xmm1, xmm1, xmm2
    vhaddpd xmm1, xmm1, xmm1
    /* Add scalar remainder */
    vaddsd  xmm1, xmm1, xmm0
    /* Store q[i] */
    vmovsd  [r8], xmm1
    add     r8, 8

    /* ---- Update s += r[i] * row_i ---- */
    vbroadcastsd ymm4, [r10]   /* broadcast r[i] */
    add     r10, 8             /* advance r pointer */

    mov     rdx, r15          /* s pointer */
    mov     rsi, r11          /* row pointer (reset to start of row) */
    mov     rcx, rbx
    shr     rcx, 2
    test    rcx, rcx
    jz      .s_scalar
.s_vec_loop:
    vmovupd ymm5, [rdx]
    vmovupd ymm6, [rsi]
    vfmadd231pd ymm5, ymm4, ymm6   /* ymm5 += ymm4 * ymm6 */
    vmovupd [rdx], ymm5
    add     rdx, 32
    add     rsi, 32
    dec     rcx
    jnz     .s_vec_loop
.s_scalar:
    mov     rcx, rbx
    and     rcx, 3
    test    rcx, rcx
    jz      .s_done
.s_scalar_loop:
    vmovsd  xmm5, [rdx]
    vmovsd  xmm6, [rsi]
    vmulsd  xmm6, xmm4, xmm6       /* xmm4 holds r[i] in low lane */
    vaddsd  xmm5, xmm5, xmm6
    vmovsd  [rdx], xmm5
    add     rdx, 8
    add     rsi, 8
    dec     rcx
    jnz     .s_scalar_loop
.s_done:

    /* Advance to next row */
    add     r11, r9

    /* Decrement row counter and loop */
    dec     r12
    jnz     .outer_loop

    /* Clean up AVX state */
    vzeroupper

    /* Restore callee-saved registers */
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

.size bicg, .-bicg
