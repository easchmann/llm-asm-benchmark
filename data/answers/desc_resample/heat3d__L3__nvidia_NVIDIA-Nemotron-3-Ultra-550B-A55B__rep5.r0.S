.section .rodata
.align 16
.LC0:
    .double 0.125
.LC1:
    .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Allocate stack space for constants:
     *   0(%rsp)  = last_vector_start
     *   8(%rsp)  = remainder
     *   16(%rsp) = sweep_counter
     */
    subq    $24, %rsp

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    movq    %rsi, %r13            /* n -> r13 (will become n_minus_2) */
    movq    %rdx, %r14            /* src = A */
    movq    %rcx, %r15            /* dst = B */

    /* Compute n_sq = n * n */
    movq    %r13, %rax
    imulq   %r13, %rax
    movq    %rax, %r12            /* temporarily hold n_sq in r12 */

    /* n_sq_bytes = n_sq * 8 */
    salq    $3, %rax
    movq    %rax, %rbp            /* rbp = n_sq_bytes */

    /* n_bytes = n * 8 */
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, %r12            /* r12 = n_bytes */

    /* n_minus_2 = n - 2 */
    movq    %r13, %rax
    subq    $2, %rax
    movq    %rax, %r13            /* r13 = n_minus_2 */

    /* total_sweeps = 2 * tsteps */
    movq    %rdi, %rax
    salq    $1, %rax
    movq    %rax, 16(%rsp)        /* store sweep_counter on stack */

    /* Load constants 0.125 and 0.25 into ymm0, ymm1 */
    vmovsd  .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0     /* ymm0 = 0.125 */
    vmovsd  .LC1(%rip), %xmm1
    vbroadcastsd %xmm1, %ymm1     /* ymm1 = 0.25 */

    /* Compute vector loop constants:
     * last_vector_start = ((n_minus_2 & ~3) * 8) - 24
     * remainder = n_minus_2 & 3
     */
    movq    %r13, %rax            /* n_minus_2 */
    movq    %rax, %rdx
    andq    $3, %rdx
    movq    %rdx, 8(%rsp)         /* remainder */
    andq    $-4, %rax             /* clear lower 2 bits */
    salq    $3, %rax              /* *8 */
    subq    $24, %rax             /* last_vector_start */
    movq    %rax, 0(%rsp)         /* last_vector_start */

sweep_loop:
    /* Initialize i-loop pointers: base_i_src = src + n_sq_bytes (i=1) */
    movq    %r14, %r8
    addq    %rbp, %r8             /* r8 = base_i_src */
    movq    %r15, %r9
    addq    %rbp, %r9             /* r9 = base_i_dst */
    movq    $1, %rcx              /* i counter */

i_loop:
    cmpq    %r13, %rcx
    jg      i_loop_end

    /* Initialize j-loop pointers: base_ij_src = base_i_src + n_bytes (j=1) */
    movq    %r8, %rsi
    addq    %r12, %rsi            /* rsi = base_ij_src */
    movq    %r9, %rdi
    addq    %r12, %rdi            /* rdi = base_ij_dst */
    movq    $1, %rdx              /* j counter */

j_loop:
    cmpq    %r13, %rdx
    jg      j_loop_end

    /* Compute neighbor base pointers */
    movq    %rsi, %r8
    subq    %rbp, %r8             /* r8 = i-1 base */
    movq    %rsi, %r9
    addq    %rbp, %r9             /* r9 = i+1 base */
    movq    %rsi, %r10
    subq    %r12, %r10            /* r10 = j-1 base */
    movq    %rsi, %r11
    addq    %r12, %r11            /* r11 = j+1 base */

    /* Vectorized k-loop */
    movq    $8, %rax              /* k byte offset for k=1 */
    cmpq    0(%rsp), %rax
    jg      vector_loop_end

vector_loop:
    /* Load center and six neighbors */
    vmovupd (%rsi, %rax), %ymm2           /* center */
    vmovupd (%r8, %rax), %ymm3            /* i-1 */
    vmovupd (%r9, %rax), %ymm4            /* i+1 */
    vmovupd (%r10, %rax), %ymm5           /* j-1 */
    vmovupd (%r11, %rax), %ymm6           /* j+1 */
    vmovupd -8(%rsi, %rax), %ymm7         /* k-1 */
    vmovupd 8(%rsi, %rax), %ymm8          /* k+1 */

    /* Sum the six neighbors */
    vaddpd  %ymm4, %ymm3, %ymm3           /* i-1 + i+1 */
    vaddpd  %ymm6, %ymm5, %ymm5           /* j-1 + j+1 */
    vaddpd  %ymm8, %ymm7, %ymm7           /* k-1 + k+1 */
    vaddpd  %ymm5, %ymm3, %ymm3           /* + j neighbors */
    vaddpd  %ymm7, %ymm3, %ymm3           /* + k neighbors */

    /* dst = center * 0.25 + neighbors_sum * 0.125 */
    vmulpd  %ymm1, %ymm2, %ymm2           /* center * 0.25 */
    vmulpd  %ymm0, %ymm3, %ymm3           /* neighbors * 0.125 */
    vaddpd  %ymm3, %ymm2, %ymm2           /* result in ymm2 */

    /* Store result */
    vmovupd %ymm2, (%rdi, %rax)

    addq    $32, %rax                     /* advance by 4 doubles */
    cmpq    0(%rsp), %rax
    jle     vector_loop

vector_loop_end:
    /* Scalar remainder loop */
    movq    8(%rsp), %rbx                 /* remainder */
    testq   %rbx, %rbx
    jz      scalar_done

scalar_loop:
    vmovsd  (%rsi, %rax), %xmm2           /* center */
    vmovsd  (%r8, %rax), %xmm3            /* i-1 */
    vaddsd  (%r9, %rax), %xmm3, %xmm3     /* + i+1 */
    vaddsd  (%r10, %rax), %xmm3, %xmm3    /* + j-1 */
    vaddsd  (%r11, %rax), %xmm3, %xmm3    /* + j+1 */
    vaddsd  -8(%rsi, %rax), %xmm3, %xmm3  /* + k-1 */
    vaddsd  8(%rsi, %rax), %xmm3, %xmm3   /* + k+1 */

    vmulsd  %xmm1, %xmm2, %xmm2           /* center * 0.25 */
    vmulsd  %xmm0, %xmm3, %xmm3           /* sum * 0.125 */
    vaddsd  %xmm3, %xmm2, %xmm2

    vmovsd  %xmm2, (%rdi, %rax)

    addq    $8, %rax
    decq    %rbx
    jnz     scalar_loop

scalar_done:
    /* Next j */
    addq    %r12, %rsi
    addq    %r12, %rdi
    incq    %rdx
    jmp     j_loop

j_loop_end:
    /* Next i */
    addq    %rbp, %r8
    addq    %rbp, %r9
    incq    %rcx
    jmp     i_loop

i_loop_end:
    /* Swap src and dst */
    movq    %r14, %rax
    movq    %r15, %r14
    movq    %rax, %r15

    /* Decrement sweep counter */
    movq    16(%rsp), %rax
    decq    %rax
    movq    %rax, 16(%rsp)
    jnz     sweep_loop

    /* Restore stack and registers */
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
.section .note.GNU-stack,"",@progbits
