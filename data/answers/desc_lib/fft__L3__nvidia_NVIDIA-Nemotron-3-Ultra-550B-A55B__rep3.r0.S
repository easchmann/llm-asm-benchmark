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
    movq    %rdi, %rbx            /* n */
    movq    %rsi, %rbp            /* save tw pointer */

    /* n == 1 : just copy the single complex number */
    cmpq    $1, %rbx
    jne     .L_n_gt_1
    vmovupd (%rdx), %xmm0
    vmovupd %xmm0, (%rcx)
    jmp     .L_cleanup

.L_n_gt_1:
    /* Compute log2(n) */
    bsrq    %rbx, %rax
    movq    %rax, %r12            /* log2_n */

    /* Bit-reversal permutation: copy x -> y in bit-reversed order */
    movq    %rbx, %r9
    shlq    $4, %r9               /* r9 = n_bytes = n * 16 */
    xorq    %r8, %r8              /* j_byte = 0 */
    xorq    %r10, %r10            /* rev_byte = 0 */
    movq    %rbx, %r11
    shlq    $3, %r11              /* r11 = bit_byte = n * 8 */

.L_bitrev_loop:
    vmovupd (%rdx, %r8), %xmm0    /* load x[j] */
    vmovupd %xmm0, (%rcx, %r10)   /* store to y[rev] */
    addq    $16, %r8              /* j_byte += 16 */

    /* Update rev_byte using bit-reversal increment */
    movq    %r11, %r13            /* bit = bit_byte */
    movq    %r10, %r14            /* rev = rev_byte */
.L_bitrev_update:
    testq   %r13, %r14
    jz      .L_bitrev_done
    xorq    %r13, %r14
    shrq    $1, %r13
    jmp     .L_bitrev_update
.L_bitrev_done:
    xorq    %r13, %r14
    movq    %r14, %r10            /* rev_byte = new rev */
    cmpq    %r8, %r9
    jne     .L_bitrev_loop

    /* Prepare for iterative FFT stages */
    movq    %rbx, %r9
    shlq    $4, %r9               /* r9 = n_bytes */
    movq    $2, %r14              /* block_size = 2 */
    movq    $1, %r15              /* half_block = 1 */
    movq    %rbx, %r10
    shrq    $1, %r10              /* twiddle_stride = n/2 */
    movq    %r12, %r13            /* remaining stages */

.L_stage_loop:
    /* block_size_bytes = block_size * 16, half_block_bytes = half_block * 16 */
    movq    %r14, %rax
    shlq    $4, %rax              /* rax = block_size_bytes */
    movq    %r15, %rdx
    shlq    $4, %rdx              /* rdx = half_block_bytes */

    xorq    %r8, %r8              /* base_byte = 0 */

.L_block_loop:
    /* a_base = y + base_byte, b_base = a_base + half_block_bytes */
    lea     (%rcx, %r8), %rdi
    lea     (%rdi, %rdx), %r11

    /* w_ptr = tw_base */
    movq    %rbp, %rsi

    /* If half_block == 1, use a simple scalar loop for the whole stage */
    cmpq    $1, %r15
    je      .L_block_scalar

    /* Vector loop: process 2 complex numbers (32 bytes) per iteration */
    movq    %rdx, %rax
    subq    $32, %rax             /* rax = vector_loop_limit */
    jl      .L_vector_done

    /* w_stride_bytes = 32 * twiddle_stride */
    movq    %r10, %rdx
    shlq    $5, %rdx              /* rdx = w_stride_bytes */

    xorq    %r12, %r12            /* j_byte = 0 */

.L_vector_loop:
    vmovupd (%rdi, %r12), %ymm0   /* a */
    vmovupd (%r11, %r12), %ymm1   /* b */
    vmovupd (%rsi), %ymm2         /* w */

    /* t = b * w (complex multiplication for 2 complex numbers) */
    vpermilpd $0, %ymm1, %ymm4    /* b_re */
    vpermilpd $1, %ymm1, %ymm5    /* b_im */
    vpermilpd $0, %ymm2, %ymm6    /* w_re */
    vpermilpd $1, %ymm2, %ymm7    /* w_im */
    vmulpd  %ymm5, %ymm7, %ymm8   /* b_im * w_im */
    vmulpd  %ymm4, %ymm6, %ymm9   /* b_re * w_re */
    vsubpd  %ymm8, %ymm9, %ymm3   /* t_re = b_re*w_re - b_im*w_im */
    vmulpd  %ymm4, %ymm7, %ymm8   /* b_re * w_im */
    vmulpd  %ymm5, %ymm6, %ymm9   /* b_im * w_re */
    vaddpd  %ymm9, %ymm8, %ymm4   /* t_im = b_re*w_im + b_im*w_re */
    vshufpd $0, %ymm3, %ymm4, %ymm5   /* interleave t_re, t_im -> t */

    vaddpd  %ymm5, %ymm0, %ymm6   /* a + t */
    vsubpd  %ymm5, %ymm0, %ymm7   /* a - t */
    vmovupd %ymm6, (%rdi, %r12)
    vmovupd %ymm7, (%r11, %r12)

    addq    $32, %r12
    addq    %rdx, %rsi            /* w_ptr += w_stride_bytes */
    cmpq    %r12, %rax
    jge     .L_vector_loop

.L_vector_done:
    /* Scalar cleanup for remaining complex numbers in this block */
    movq    %r15, %rax
    shlq    $4, %rax              /* rax = half_block_bytes */

.L_scalar_loop:
    cmpq    %rax, %r12
    jge     .L_block_done

    vmovupd (%rdi, %r12), %xmm0   /* a */
    vmovupd (%r11, %r12), %xmm1   /* b */
    vmovupd (%rsi), %xmm2         /* w */

    /* Scalar complex multiplication */
    vpermilpd $0, %xmm1, %xmm3    /* b_re */
    vpermilpd $1, %xmm1, %xmm4    /* b_im */
    vpermilpd $0, %xmm2, %xmm5    /* w_re */
    vpermilpd $1, %xmm2, %xmm6    /* w_im */
    vmulpd  %xmm4, %xmm6, %xmm7   /* b_im * w_im */
    vmulpd  %xmm3, %xmm5, %xmm8   /* b_re * w_re */
    vsubpd  %xmm7, %xmm8, %xmm7   /* t_re */
    vmulpd  %xmm3, %xmm6, %xmm8   /* b_re * w_im */
    vmulpd  %xmm4, %xmm5, %xmm9   /* b_im * w_re */
    vaddpd  %xmm9, %xmm8, %xmm8   /* t_im */
    vshufpd $0, %xmm7, %xmm8, %xmm9   /* t */
    vaddpd  %xmm9, %xmm0, %xmm10  /* a + t */
    vsubpd  %xmm9, %xmm0, %xmm11  /* a - t */
    vmovupd %xmm10, (%rdi, %r12)
    vmovupd %xmm11, (%r11, %r12)

    addq    $16, %r12
    addq    $16, %rsi             /* w_ptr += 16 */
    jmp     .L_scalar_loop

.L_block_done:
    /* Next block */
    movq    %r14, %rax
    shlq    $4, %rax
    addq    %rax, %r8
    cmpq    %r9, %r8
    jl      .L_block_loop
    jmp     .L_next_stage

.L_block_scalar:
    /* Stage with half_block == 1: w is always tw[0] = (1,0) */
    vmovupd (%rbp), %xmm2         /* w = (1,0) */
    movq    %rcx, %rdi            /* y_base */

.L_block_scalar_loop:
    vmovupd (%rdi, %r8), %xmm0
    vmovupd 16(%rdi, %r8), %xmm1

    /* t = b * w (w = (1,0) so t = b, but we do generic multiply) */
    vpermilpd $0, %xmm1, %xmm3
    vpermilpd $1, %xmm1, %xmm4
    vpermilpd $0, %xmm2, %xmm5
    vpermilpd $1, %xmm2, %xmm6
    vmulpd  %xmm4, %xmm6, %xmm7
    vmulpd  %xmm3, %xmm5, %xmm8
    vsubpd  %xmm7, %xmm8, %xmm7
    vmulpd  %xmm3, %xmm6, %xmm8
    vmulpd  %xmm4, %xmm5, %xmm9
    vaddpd  %xmm9, %xmm8, %xmm8
    vshufpd $0, %xmm7, %xmm8, %xmm9
    vaddpd  %xmm9, %xmm0, %xmm10
    vsubpd  %xmm9, %xmm0, %xmm11
    vmovupd %xmm10, (%rdi, %r8)
    vmovupd %xmm11, 16(%rdi, %r8)

    addq    $32, %r8
    cmpq    %r9, %r8
    jl      .L_block_scalar_loop
    jmp     .L_next_stage

.L_next_stage:
    /* Prepare next stage */
    shlq    $1, %r14              /* block_size *= 2 */
    shlq    $1, %r15              /* half_block *= 2 */
    shrq    $1, %r10              /* twiddle_stride /= 2 */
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
