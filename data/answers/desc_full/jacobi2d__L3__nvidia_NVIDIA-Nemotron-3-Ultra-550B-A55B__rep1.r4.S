.section .rodata
.align 32
const_0_2_vec:
    .double 0.2, 0.2, 0.2, 0.2
const_0_2_scalar:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function

.macro jacobi_step src:req dst:req
    /* Initialize row pointers for i=1 */
    leaq (\src, %rbx), %rdx        /* src_row = src + stride (row 1) */
    movq \src, %rsi                /* src_row_up = src (row 0) */
    leaq (\src, %rbx, 2), %rdi     /* src_row_down = src + 2*stride (row 2) */
    leaq (\dst, %rbx), %r14        /* dst_row = dst + stride (row 1) */

    movq $1, %rax                  /* i = 1 */
.Lrow_loop\@:
    /* Vectorized column loop */
    movq $1, %rcx                  /* j = 1 */
    cmpq %r12, %rcx                /* compare j with n-5 (signed) */
    jg .Lvec_done\@                /* if j > n-5, skip vector loop */
.Lvec_loop\@:
    vmovupd (%rdx, %rcx, 8), %ymm0          /* center */
    vmovupd -8(%rdx, %rcx, 8), %ymm1        /* left */
    vmovupd 8(%rdx, %rcx, 8), %ymm2         /* right */
    vmovupd (%rsi, %rcx, 8), %ymm3          /* up */
    vmovupd (%rdi, %rcx, 8), %ymm4          /* down */

    vaddpd %ymm1, %ymm0, %ymm5
    vaddpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5

    vmulpd %ymm6, %ymm5, %ymm5              /* multiply by 0.2 */

    vmovupd %ymm5, (%r14, %rcx, 8)          /* store */

    addq $4, %rcx
    cmpq %r12, %rcx                /* compare j with n-5 */
    jle .Lvec_loop\@               /* continue while j <= n-5 */
.Lvec_done\@:
    /* Scalar column loop for remainder */
    /* rcx now holds first j not processed by vector loop */
.Lscalar_loop\@:
    cmpq %r13, %rcx                /* compare j with n-2 */
    jg .Lrow_done\@                /* if j > n-2, row done */

    movsd (%rdx, %rcx, 8), %xmm0          /* center */
    movsd -8(%rdx, %rcx, 8), %xmm1        /* left */
    addsd %xmm1, %xmm0
    movsd 8(%rdx, %rcx, 8), %xmm1         /* right */
    addsd %xmm1, %xmm0
    movsd (%rsi, %rcx, 8), %xmm1          /* up */
    addsd %xmm1, %xmm0
    movsd (%rdi, %rcx, 8), %xmm1          /* down */
    addsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0                    /* multiply by 0.2 */
    movsd %xmm0, (%r14, %rcx, 8)          /* store */

    incq %rcx
    jmp .Lscalar_loop\@
.Lrow_done\@:
    /* Advance to next row */
    addq %rbx, %rdx
    addq %rbx, %rsi
    addq %rbx, %rdi
    addq %rbx, %r14
    incq %rax
    cmpq %r13, %rax                /* compare i with n-2 */
    jle .Lrow_loop\@
.endm

jacobi2d:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load arguments */
    movq %rdi, %r8    /* tsteps */
    movq %rsi, %r9    /* n */
    movq %rdx, %r10   /* A */
    movq %rcx, %r11   /* B */

    /* Compute stride = n * 8 */
    leaq (, %r9, 8), %rbx

    /* Compute loop limits */
    leaq -5(%r9), %r12    /* n_minus_5 (signed) */
    leaq -2(%r9), %r13    /* row_limit = n-2, also col_limit for scalar */

    /* Load constants */
    vbroadcastsd const_0_2_vec(%rip), %ymm6
    vmovsd const_0_2_scalar(%rip), %xmm7

    /* Check tsteps */
    testq %r8, %r8
    jz .Lend

.Ltsteps_loop:
    /* Step 1: A -> B */
    jacobi_step %r10, %r11

    /* Swap src and dst for step 2 */
    xchgq %r10, %r11

    /* Step 2: B -> A */
    jacobi_step %r10, %r11

    /* Swap back */
    xchgq %r10, %r11

    decq %r8
    jnz .Ltsteps_loop

.Lend:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size jacobi2d, .-jacobi2d
