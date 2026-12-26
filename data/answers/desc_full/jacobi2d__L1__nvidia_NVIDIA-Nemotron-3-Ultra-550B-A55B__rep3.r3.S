.section .text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    /* Prologue: save callee-saved registers */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Arguments: RDI = tsteps, RSI = n, RDX = A, RCX = B */
    mov %rsi, %r10                /* r10 = n */
    mov %rdx, %r8                 /* r8  = A (src base) */
    mov %rcx, %r9                 /* r9  = B (dst base) */
    mov %rdi, %rcx                /* rcx = tsteps */
    shl $1, %rcx                  /* rcx = 2 * tsteps (number of sweeps) */

    /* Stride in bytes = n * 8 */
    lea (,%r10,8), %r11           /* r11 = n * 8 */

    /* Number of interior rows = n - 2 */
    mov %r10, %r15
    sub $2, %r15                  /* r15 = i_count */

    /* Vector loop limit offset = 8 + vec_count * 32 */
    mov %r10, %r13
    sub $2, %r13                  /* r13 = n-2 */
    mov %r13, %r14
    and $3, %r14                  /* r14 = rem_count = (n-2) % 4 */
    shr $2, %r13                  /* r13 = vec_count = (n-2) / 4 */
    /* compute 8 + vec_count * 32 */
    shl $5, %r13                  /* r13 = vec_count * 32 */
    add $8, %r13                  /* r13 = 8 + vec_count * 32 */

    /* Scalar loop end offset = stride - 8 = n*8 - 8 */
    lea -8(%r11), %r14            /* r14 = scalar_end_offset */

    /* Broadcast 0.2 to all lanes of YMM0 */
    vbroadcastsd c_0_2(%rip), %ymm0

.time_loop:
    /* Initialize row pointers for this sweep */
    mov %r8, %rax                 /* src_im1 = row 0 */
    lea (%r8,%r11), %rdi          /* src_i   = row 1 */
    lea (%r8,%r11,2), %rsi        /* src_ip1 = row 2 */
    lea (%r9,%r11), %rdx          /* dst_row = row 1 */

    mov %r15, %rbx                /* rbx = i_count (rows to process) */

.i_loop:
    /* Vectorized inner loop (4 doubles per iteration) */
    mov $8, %r12                  /* byte offset for column j=1 */
    cmp %r13, %r12
    jge .scalar_loop

.vector_loop:
    /* Load center row: left, center, right */
    vmovupd -8(%rdi,%r12), %ymm4   /* c_jm1 */
    vmovupd (%rdi,%r12), %ymm5     /* c_j   */
    vmovupd 8(%rdi,%r12), %ymm6    /* c_jp1 */
    /* Load up and down rows: center column only */
    vmovupd (%rax,%r12), %ymm1     /* up_j  */
    vmovupd (%rsi,%r12), %ymm2     /* dn_j  */

    /* Compute: c_j + c_jm1 + c_jp1 + up_j + dn_j */
    vaddpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm1, %ymm5, %ymm5
    vaddpd %ymm2, %ymm5, %ymm5
    /* Multiply by 0.2 */
    vmulpd %ymm0, %ymm5, %ymm5
    /* Store result */
    vmovupd %ymm5, (%rdx,%r12)

    add $32, %r12                 /* advance by 4 doubles (32 bytes) */
    cmp %r13, %r12
    jl .vector_loop

.scalar_loop:
    cmp %r14, %r12
    jge .end_i_loop

    /* Scalar remainder loop (1 double per iteration) */
    vmovsd (%rdi,%r12), %xmm1        /* center */
    vmovsd -8(%rdi,%r12), %xmm2      /* left   */
    vmovsd 8(%rdi,%r12), %xmm3       /* right  */
    vmovsd (%rax,%r12), %xmm4        /* up     */
    vmovsd (%rsi,%r12), %xmm5        /* down   */

    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1       /* xmm0 holds 0.2 */
    vmovsd %xmm1, (%rdx,%r12)

    add $8, %r12
    jmp .scalar_loop

.end_i_loop:
    /* Advance row pointers by one stride */
    add %r11, %rax
    add %r11, %rdi
    add %r11, %rsi
    add %r11, %rdx

    dec %rbx
    jnz .i_loop

    /* Swap source and destination for next sweep */
    xchg %r8, %r9

    dec %rcx
    jnz .time_loop

    /* Epilogue: restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size jacobi2d, .-jacobi2d

.section .rodata
.align 8
c_0_2:
    .double 0.2
