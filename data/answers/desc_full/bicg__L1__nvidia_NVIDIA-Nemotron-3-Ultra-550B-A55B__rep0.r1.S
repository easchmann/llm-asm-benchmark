.globl bicg
.type bicg, @function
.p2align 4
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments */
    movq    %rdi, %r10          /* m */
    movq    %rsi, %r11          /* n */
    /* %rdx = A, %rcx = s, %r8 = q, %r9 = p */
    movq    16(%rbp), %r12      /* r (7th argument on stack) */

    /* Zero s array (m elements) */
    movq    %rcx, %rbx          /* s pointer */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r10, %rax
    shrq    $2, %rax            /* m / 4 */
    testq   %rax, %rax
    jz      1f
.Lzero_vec:
    vmovupd %ymm0, (%rbx)
    addq    $32, %rbx
    decq    %rax
    jnz     .Lzero_vec
1:
    movq    %r10, %rax
    andq    $3, %rax            /* m % 4 */
    jz      2f
.Lzero_scalar:
    vmovq   %xmm0, (%rbx)
    addq    $8, %rbx
    decq    %rax
    jnz     .Lzero_scalar
2:

    /* Setup for outer loop over rows */
    movq    %rdx, %r14          /* A base */
    movq    %r9, %r15           /* p base */
    movq    %r10, %rbx
    shlq    $3, %rbx            /* m8 = m * 8 (bytes per row) */
    xorq    %r13, %r13          /* i = 0 */

    /* Precompute vector count and remainder */
    movq    %r10, %r9
    shrq    $2, %r9             /* vec_count = m / 4 */
    movq    %r10, %r10
    andq    $3, %r10            /* rem = m % 4 */

.Louter_loop:
    cmpq    %r13, %r11
    jle     .Louter_done

    /* Load r[i] and broadcast to ymm1 */
    vmovsd  (%r12,%r13,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Initialize pointers for inner loop */
    movq    %r9, %rdi           /* vec_count */
    movq    %r14, %rdx          /* A_ptr */
    movq    %r15, %rsi          /* p_ptr */
    movq    %rcx, %rax          /* s_ptr */

    vxorpd  %ymm0, %ymm0, %ymm0 /* q accumulator */

    testq   %rdi, %rdi
    jz      .Lvec_done

.Lvector_loop:
    vmovupd (%rdx), %ymm2       /* load 4 A elements */
    vmovupd (%rsi), %ymm3       /* load 4 p elements */
    vmulpd  %ymm3, %ymm2, %ymm5 /* A * p */
    vaddpd  %ymm5, %ymm0, %ymm0 /* accumulate q */

    vmovupd (%rax), %ymm4       /* load 4 s elements */
    vmulpd  %ymm2, %ymm1, %ymm5 /* r_i * A */
    vaddpd  %ymm5, %ymm4, %ymm4 /* s += r_i * A */
    vmovupd %ymm4, (%rax)       /* store 4 s elements */

    addq    $32, %rdx
    addq    $32, %rsi
    addq    $32, %rax
    decq    %rdi
    jnz     .Lvector_loop

.Lvec_done:
    /* Horizontal sum of ymm0 -> xmm0 (use xmm2, xmm3 as temporaries) */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* Remainder loop (1-3 elements) */
    movq    %r10, %rdi          /* rem */
    testq   %rdi, %rdi
    jz      .Lstore_q

.Lremainder_loop:
    vmovsd  (%rdx), %xmm2       /* A */
    vmovsd  (%rsi), %xmm3       /* p */
    vmulsd  %xmm3, %xmm2, %xmm2 /* A * p */
    vaddsd  %xmm2, %xmm0, %xmm0 /* accumulate q */

    vmovsd  (%rax), %xmm2       /* s */
    vmulsd  %xmm1, %xmm2, %xmm3 /* r_i * A */
    vaddsd  %xmm3, %xmm2, %xmm3 /* s += r_i * A */
    vmovsd  %xmm3, (%rax)       /* store s */

    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rax
    decq    %rdi
    jnz     .Lremainder_loop

.Lstore_q:
    vmovsd  %xmm0, (%r8,%r13,8) /* store q[i] */

    /* Next row */
    addq    %rbx, %r14          /* A_row += m8 */
    incq    %r13
    jmp     .Louter_loop

.Louter_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size bicg, .-bicg
