.macro UPDATE SRC DST
    /* i loop: 1 <= i <= n-2 */
    mov $1, %r10
.L_i_loop_\@:
    cmp %r14, %r10
    jg .L_i_end_\@

    /* base_i_src = SRC + i * stride_i */
    mov %r10, %rax
    imul %r12, %rax
    add \SRC, %rax
    mov %rax, %rbx                /* rbx = base_i_src */

    /* base_i_dst = DST + (base_i_src - SRC) */
    mov %rbx, %rax
    sub \SRC, %rax
    add \DST, %rax                /* rax = base_i_dst */

    /* j loop: 1 <= j <= n-2 */
    lea (%rbx, %r13), %rsi        /* rsi = p_ij_src for j=1 */
    lea (%rax, %r13), %rdi        /* rdi = p_ij_dst for j=1 */
    mov $1, %r11
.L_j_loop_\@:
    cmp %r15, %r11
    jg .L_j_end_\@

    /* save base_i_dst, i, j */
    push %rax
    push %r10
    push %r11

    /* set up pointers for k loop */
    lea 8(%rsi), %r10             /* r10 = p_center (k=1) */
    lea 8(%rdi), %r11             /* r11 = p_dst    (k=1) */

    /* k loop: 1 <= k <= n-2 */
    mov %r14, %rax                /* k_limit = n-2 */
.L_k_loop_\@:
    /* load center */
    movsd (%r10), %xmm4
    xorpd %xmm5, %xmm5            /* sum = 0 */

    /* ip1 (i+1, j, k) */
    add %r12, %r10
    movsd (%r10), %xmm6
    addsd %xmm6, %xmm5
    sub %r12, %r10

    /* im1 (i-1, j, k) */
    sub %r12, %r10
    movsd (%r10), %xmm6
    addsd %xmm6, %xmm5
    add %r12, %r10

    /* jp1 (i, j+1, k) */
    add %r13, %r10
    movsd (%r10), %xmm6
    addsd %xmm6, %xmm5
    sub %r13, %r10

    /* jm1 (i, j-1, k) */
    sub %r13, %r10
    movsd (%r10), %xmm6
    addsd %xmm6, %xmm5
    add %r13, %r10

    /* kp1 (i, j, k+1) */
    movsd 8(%r10), %xmm6
    addsd %xmm6, %xmm5

    /* km1 (i, j, k-1) */
    movsd -8(%r10), %xmm6
    addsd %xmm6, %xmm5

    /* val = center + 0.125 * (sum - 6*center) */
    movapd %xmm4, %xmm6
    mulsd %xmm1, %xmm6            /* 6*center */
    subsd %xmm6, %xmm5            /* sum - 6*center */
    mulsd %xmm0, %xmm5            /* *0.125 */
    addsd %xmm5, %xmm4            /* val */
    movsd %xmm4, (%r11)           /* store */

    /* next k */
    add $8, %r10
    add $8, %r11
    dec %rax
    jnz .L_k_loop_\@

    /* restore base_i_dst, i, j */
    pop %r11
    pop %r10
    pop %rax

    /* next j */
    add %r13, %rsi
    add %r13, %rdi
    inc %r11
    jmp .L_j_loop_\@
.L_j_end_\@:

    /* next i */
    inc %r10
    jmp .L_i_loop_\@
.L_i_end_\@:
.endm

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    mov %rdi, %r8                 /* tsteps counter */
    mov %rsi, %r9                 /* n */

    /* stride_j = n * 8 (bytes) */
    mov %rsi, %rax
    shl $3, %rax
    mov %rax, %r13

    /* stride_i = n * stride_j = n*n*8 */
    mov %rsi, %rax
    imul %r13, %rax
    mov %rax, %r12

    /* loop limits: n-2 */
    mov %rsi, %rax
    sub $2, %rax
    mov %rax, %r14                /* i_limit */
    mov %rax, %r15                /* j_limit */

    /* constants: 0.125 and 6.0 */
    mov $0x3FC0000000000000, %rax /* 0.125 */
    movq %rax, %xmm0
    mov $0x4018000000000000, %rax /* 6.0 */
    movq %rax, %xmm1

/* time-step loop */
.L_tsteps_loop:
    UPDATE %rdx, %rcx             /* B <- A */
    UPDATE %rcx, %rdx             /* A <- B */
    dec %r8
    jnz .L_tsteps_loop

    /* restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
