.section .text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    /* Prologue: save callee-saved registers */
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    /* Arguments: RDI = tsteps, RSI = n, RDX = A, RCX = B */
    mov r10, rsi                /* r10 = n */
    mov r8, rdx                 /* r8  = A (src base) */
    mov r9, rcx                 /* r9  = B (dst base) */
    mov rcx, rdi                /* rcx = tsteps */
    shl rcx, 1                  /* rcx = 2 * tsteps (number of sweeps) */

    /* Stride in bytes = n * 8 */
    lea r11, [r10*8]            /* r11 = stride */

    /* Number of interior rows = n - 2 */
    mov r15, r10
    sub r15, 2                  /* r15 = i_count */

    /* Vector loop limit offset = 8 + ((n-2)/4)*32 */
    mov r13, r10
    sub r13, 2                  /* r13 = n-2 */
    mov r14, r13
    and r14, 3                  /* r14 = rem_count = (n-2) % 4 */
    shr r13, 2                  /* r13 = vec_count = (n-2) / 4 */
    lea r13, [8 + r13*32]       /* r13 = vec_limit_offset */

    /* Scalar loop end offset = stride - 8 = n*8 - 8 */
    lea r14, [r11 - 8]          /* r14 = scalar_end_offset */

    /* Broadcast 0.2 to all lanes of YMM0 (XMM0 gets low 64 bits) */
    vbroadcastsd ymm0, [rel c_0_2]

.time_loop:
    /* Initialize row pointers for this sweep */
    mov rax, r8                 /* src_im1 = row 0 */
    lea rdi, [r8 + r11]         /* src_i   = row 1 */
    lea rsi, [r8 + 2*r11]       /* src_ip1 = row 2 */
    lea rdx, [r9 + r11]         /* dst_row = row 1 */

    mov rbx, r15                /* rbx = i_count (rows to process) */

.i_loop:
    /* Vectorized inner loop (4 doubles per iteration) */
    mov r12, 8                  /* byte offset for column j=1 */
    cmp r12, r13
    jge .scalar_loop

.vector_loop:
    /* Load center row: left, center, right */
    vmovupd ymm4, [rdi + r12 - 8]   /* c_jm1 */
    vmovupd ymm5, [rdi + r12]       /* c_j   */
    vmovupd ymm6, [rdi + r12 + 8]   /* c_jp1 */
    /* Load up and down rows: center column only */
    vmovupd ymm1, [rax + r12]       /* up_j  */
    vmovupd ymm2, [rsi + r12]       /* dn_j  */

    /* Compute: c_j + c_jm1 + c_jp1 + up_j + dn_j */
    vaddpd ymm5, ymm4
    vaddpd ymm5, ymm6
    vaddpd ymm5, ymm1
    vaddpd ymm5, ymm2
    /* Multiply by 0.2 */
    vmulpd ymm5, ymm0
    /* Store result */
    vmovupd [rdx + r12], ymm5

    add r12, 32                 /* advance by 4 doubles (32 bytes) */
    cmp r12, r13
    jl .vector_loop

.scalar_loop:
    cmp r12, r14
    jge .end_i_loop

    /* Scalar remainder loop (1 double per iteration) */
    vmovsd xmm1, [rdi + r12]        /* center */
    vmovsd xmm2, [rdi + r12 - 8]    /* left   */
    vmovsd xmm3, [rdi + r12 + 8]    /* right  */
    vmovsd xmm4, [rax + r12]        /* up     */
    vmovsd xmm5, [rsi + r12]        /* down   */

    vaddsd xmm1, xmm2
    vaddsd xmm1, xmm3
    vaddsd xmm1, xmm4
    vaddsd xmm1, xmm5
    vmulsd xmm1, xmm0               /* xmm0 holds 0.2 */
    vmovsd [rdx + r12], xmm1

    add r12, 8
    jmp .scalar_loop

.end_i_loop:
    /* Advance row pointers by one stride */
    add rax, r11
    add rdi, r11
    add rsi, r11
    add rdx, r11

    dec rbx
    jnz .i_loop

    /* Swap source and destination for next sweep */
    xchg r8, r9

    dec rcx
    jnz .time_loop

    /* Epilogue: restore callee-saved registers */
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 8
c_0_2:
    .double 0.2

.size jacobi2d, .-jacobi2d
