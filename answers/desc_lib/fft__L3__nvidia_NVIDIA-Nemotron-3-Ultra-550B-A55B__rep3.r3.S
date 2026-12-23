.section .text
.globl fft
.type fft, @function
fft:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: n in %rdi, tw in %rsi, x in %rdx, y in %rcx */
    movq    %rdi, %rbx            /* n (complex count) */
    movq    %rsi, %rbp            /* tw pointer */

    /* n == 1 : just copy the single complex number */
    cmpq    $1, %rbx
    jne     .L_n_gt_1
    vmovupd (%rdx), %xmm0
    vmovupd %xmm0, (%rcx)
    jmp     .L_cleanup

.L_n_gt_1:
    /* Bit-reversal permutation: copy x -> y in bit-reversed order */
    /* n_byte = n * 16 */
    movq    %rbx, %r12
    shlq    $4, %r12              /* r12 = n_byte */
    /* n_half_byte = n * 8 */
    movq    %rbx, %r13
    shlq    $3, %r13              /* r13 = n_half_byte (constant for bitrev) */

    xorq    %r8, %r8              /* j_byte = 0 */
    xorq    %r9, %r9              /* rev_byte = 0 */

.L_bitrev_loop:
    /* Copy complex number j to position rev */
    vmovupd (%rdx, %r8), %xmm0    /* x[j_byte] */
    vmovupd %xmm0, (%rcx, %r9)    /* y[rev_byte] */

    addq    $16, %r8              /* j_byte += 16 */

    /* Compute next rev_byte using bit-reversal increment */
    movq    %r9, %r10             /* temp = rev_byte */
    movq    %r13, %r11            /* bit = n_half_byte */
.L_bitrev_update:
    testq   %r11, %r10
    jz      .L_bitrev_flip
    xorq    %r11, %r10
    shrq    $1, %r11
    jmp     .L_bitrev_update
.L_bitrev_flip:
    xorq    %r11, %r10
    movq    %r10, %r9             /* rev_byte = new_rev */

    cmpq    %r8, %r12
    jne     .L_bitrev_loop

    /* First stage (block_size=2, half_block=1, w=1) */
    /* Number of blocks = n/2 */
    movq    %rbx, %rax
    shrq    $1, %rax              /* n/2 */
    xorq    %r8, %r8              /* block_start_byte = 0 */
.L_first_stage_block:
    leaq    (%rcx, %r8), %r9      /* a_ptr */
    leaq    16(%rcx, %r8), %r10   /* b_ptr */
    vmovupd (%r9), %xmm0          /* a */
    vmovupd (%r10), %xmm1         /* b */
    vaddpd  %xmm1, %xmm0, %xmm2   /* a + b */
    vsubpd  %xmm1, %xmm0, %xmm3   /* a - b */
    vmovupd %xmm2, (%r9)
    vmovupd %xmm3, (%r10)
    addq    $32, %r8              /* block_start_byte += 32 */
    decq    %rax
    jnz     .L_first_stage_block

    /* Prepare for remaining stages */
    bsrq    %rbx, %r13            /* log2_n */
    decq    %r13                  /* stages left after first stage */
    jz      .L_cleanup            /* if n==2, we are done */

    movq    $32, %r14             /* half_block_byte = 16*2 = 32 */
    movq    %r12, %r15
    shrq    $2, %r15              /* twiddle_stride_byte = n_byte/4 (for stage 2) */
    movq    %r14, %r11
    shlq    $1, %r11              /* block_size_byte = 64 */

.L_stage_loop:
    /* half_block_byte in %r14, twiddle_stride_byte in %r15, block_size_byte in %r11 */
    xorq    %r8, %r8              /* block_start_byte = 0 */

.L_block_loop:
    leaq    (%rcx, %r8), %r9      /* a_base */
    leaq    (%r9, %r14), %r10     /* b_base = a_base + half_block_byte */

    xorq    %rax, %rax            /* k_byte = 0 */
    xorq    %rdx, %rdx            /* w_byte = 0 */

.L_inner_loop:
    /* Load a, b, w */
    vmovupd (%r9, %rax), %xmm0    /* a */
    vmovupd (%r10, %rax), %xmm1   /* b */
    vmovupd (%rbp, %rdx), %xmm2   /* w */

    /* Complex multiplication: t = b * w */
    vpermilpd $0, %xmm1, %xmm3    /* b_re */
    vpermilpd $1, %xmm1, %xmm4    /* b_im */
    vpermilpd $0, %xmm2, %xmm5    /* w_re */
    vpermilpd $1, %xmm2, %xmm6    /* w_im */
    vmulpd  %xmm4, %xmm6, %xmm7   /* b_im * w_im */
    vmulpd  %xmm3, %xmm5, %xmm8   /* b_re * w_re */
    vsubpd  %xmm7, %xmm8, %xmm7   /* t_re = b_re*w_re - b_im*w_im */
    vmulpd  %xmm3, %xmm6, %xmm8   /* b_re * w_im */
    vmulpd  %xmm4, %xmm5, %xmm9   /* b_im * w_re */
    vaddpd  %xmm9, %xmm8, %xmm8   /* t_im = b_re*w_im + b_im*w_re */
    vshufpd $0, %xmm7, %xmm8, %xmm9 /* t = [t_re, t_im] */

    /* Butterfly: a +/- t */
    vaddpd  %xmm9, %xmm0, %xmm3   /* a + t */
    vsubpd  %xmm9, %xmm0, %xmm4   /* a - t */
    vmovupd %xmm3, (%r9, %rax)
    vmovupd %xmm4, (%r10, %rax)

    addq    $16, %rax             /* k_byte += 16 */
    addq    %r15, %rdx            /* w_byte += twiddle_stride_byte */
    cmpq    %r14, %rax
    jl      .L_inner_loop

    /* Next block */
    addq    %r11, %r8             /* block_start_byte += block_size_byte */
    cmpq    %r12, %r8
    jl      .L_block_loop

    /* Next stage */
    shlq    $1, %r14              /* half_block_byte *= 2 */
    shrq    $1, %r15              /* twiddle_stride_byte /= 2 */
    shlq    $1, %r11              /* block_size_byte *= 2 */
    decq    %r13
    jnz     .L_stage_loop

.L_cleanup:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size fft, .-fft
