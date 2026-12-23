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
    movq    %rsi, %rbp            /* tw pointer */

    /* n == 1 : just copy the single complex number */
    cmpq    $1, %rbx
    jne     .L_n_gt_1
    vmovupd (%rdx), %xmm0
    vmovupd %xmm0, (%rcx)
    jmp     .L_cleanup

.L_n_gt_1:
    /* Bit-reversal permutation: copy x -> y in bit-reversed order */
    movq    %rbx, %r8             /* n */
    shlq    $4, %r8               /* r8 = n_bytes = n * 16 */
    xorq    %r9, %r9              /* j = 0 */
    xorq    %r10, %r10            /* rev = 0 */

.L_bitrev_loop:
    /* Copy complex number j to position rev */
    vmovupd (%rdx, %r9, 8), %xmm0     /* x[j] - j*16 bytes */
    vmovupd %xmm0, (%rcx, %r10, 8)    /* y[rev] */

    incq    %r9                     /* j++ */
    
    /* Compute next rev using bit-reversal increment */
    movq    %rbx, %r11
    shrq    $1, %r11                /* bit = n/2 */
    movq    %r10, %r12
.L_bitrev_update:
    testq   %r11, %r12
    jz      .L_bitrev_flip
    xorq    %r11, %r12
    shrq    $1, %r11
    jmp     .L_bitrev_update
.L_bitrev_flip:
    xorq    %r11, %r12
    movq    %r12, %r10              /* rev = new_rev */

    cmpq    %r9, %rbx
    jne     .L_bitrev_loop

    /* Prepare for iterative FFT stages */
    movq    $2, %r14                /* block_size = 2 */
    movq    $1, %r15                /* half_block = 1 */
    movq    %rbx, %r10
    shrq    $1, %r10                /* twiddle_stride = n/2 */
    bsrq    %rbx, %r13              /* log2_n = number of stages */

.L_stage_loop:
    /* block_size in %r14, half_block in %r15, twiddle_stride in %r10 */
    
    /* Process all blocks in this stage */
    xorq    %r8, %r8                /* block_start = 0 (in complex numbers) */

.L_block_loop:
    /* a_base = y + block_start * 16 */
    leaq    (%rcx, %r8, 8), %rdi    /* a_base */
    /* b_base = a_base + half_block * 16 */
    leaq    (%rdi, %r15, 8), %r11   /* b_base */

    /* Twiddle base pointer */
    movq    %rbp, %rsi              /* w_ptr */

    /* Special case: half_block == 1 (first stage, twiddle = 1) */
    cmpq    $1, %r15
    je      .L_block_half1

    /* Vector loop: process 2 complex numbers (32 bytes) per iteration */
    /* Number of complex numbers in half_block = %r15 */
    /* Vector iterations = half_block / 2 */
    movq    %r15, %rax
    shrq    $1, %rax                /* vector_iters = half_block / 2 */
    testq   %rax, %rax
    jz      .L_vector_done

    /* w_stride_bytes = 2 * twiddle_stride * 16 = 32 * twiddle_stride */
    movq    %r10, %rdx
    shlq    $5, %rdx                /* rdx = w_stride_bytes */

    xorq    %r12, %r12              /* k = 0 (complex index within half_block) */

.L_vector_loop:
    /* Load a, b, w */
    vmovupd (%rdi, %r12, 8), %ymm0      /* a[2k], a[2k+1] */
    vmovupd (%r11, %r12, 8), %ymm1      /* b[2k], b[2k+1] */
    vmovupd (%rsi), %ymm2               /* w[2k], w[2k+1] */

    /* Complex multiplication: t = b * w (for 2 complex numbers) */
    vpermilpd $0, %ymm1, %ymm4          /* b_re */
    vpermilpd $1, %ymm1, %ymm5          /* b_im */
    vpermilpd $0, %ymm2, %ymm6          /* w_re */
    vpermilpd $1, %ymm2, %ymm7          /* w_im */
    vmulpd  %ymm5, %ymm7, %ymm8         /* b_im * w_im */
    vmulpd  %ymm4, %ymm6, %ymm9         /* b_re * w_re */
    vsubpd  %ymm8, %ymm9, %ymm3         /* t_re = b_re*w_re - b_im*w_im */
    vmulpd  %ymm4, %ymm7, %ymm8         /* b_re * w_im */
    vmulpd  %ymm5, %ymm6, %ymm9         /* b_im * w_re */
    vaddpd  %ymm9, %ymm8, %ymm4         /* t_im = b_re*w_im + b_im*w_re */
    vshufpd $0, %ymm3, %ymm4, %ymm5     /* t = [t_re0, t_im0, t_re1, t_im1] */

    /* Butterfly: a +/- t */
    vaddpd  %ymm5, %ymm0, %ymm6         /* a + t */
    vsubpd  %ymm5, %ymm0, %ymm7         /* a - t */
    vmovupd %ymm6, (%rdi, %r12, 8)
    vmovupd %ymm7, (%r11, %r12, 8)

    addq    $2, %r12                    /* k += 2 */
    addq    %rdx, %rsi                  /* w_ptr += w_stride_bytes */
    decq    %rax
    jnz     .L_vector_loop

.L_vector_done:
    /* Scalar cleanup for odd half_block */
    testq   $1, %r15
    jz      .L_block_done

    /* Last complex number in half_block */
    movq    %r15, %rax
    decq    %rax                        /* k = half_block - 1 */
    vmovupd (%rdi, %rax, 8), %xmm0      /* a */
    vmovupd (%r11, %rax, 8), %xmm1      /* b */
    vmovupd (%rsi), %xmm2               /* w */

    /* Scalar complex multiplication */
    vpermilpd $0, %xmm1, %xmm3          /* b_re */
    vpermilpd $1, %xmm1, %xmm4          /* b_im */
    vpermilpd $0, %xmm2, %xmm5          /* w_re */
    vpermilpd $1, %xmm2, %xmm6          /* w_im */
    vmulpd  %xmm4, %xmm6, %xmm7         /* b_im * w_im */
    vmulpd  %xmm3, %xmm5, %xmm8         /* b_re * w_re */
    vsubpd  %xmm7, %xmm8, %xmm7         /* t_re */
    vmulpd  %xmm3, %xmm6, %xmm8         /* b_re * w_im */
    vmulpd  %xmm4, %xmm5, %xmm9         /* b_im * w_re */
    vaddpd  %xmm9, %xmm8, %xmm8         /* t_im */
    vshufpd $0, %xmm7, %xmm8, %xmm9     /* t */
    vaddpd  %xmm9, %xmm0, %xmm10        /* a + t */
    vsubpd  %xmm9, %xmm0, %xmm11        /* a - t */
    vmovupd %xmm10, (%rdi, %rax, 8)
    vmovupd %xmm11, (%r11, %rax, 8)

    jmp     .L_block_done

.L_block_half1:
    /* half_block == 1: w = tw[0] = (1, 0) */
    /* Process all blocks with simple butterfly */
    movq    %rbx, %rax
    shrq    $1, %rax                    /* n/2 blocks */
    xorq    %r12, %r12                  /* block index */

.L_block1_loop:
    vmovupd (%rcx, %r12, 16), %xmm0     /* a = y[2*block] */
    vmovupd 16(%rcx, %r12, 16), %xmm1   /* b = y[2*block+1] */
    /* w = (1,0) so t = b */
    vaddpd  %xmm1, %xmm0, %xmm2         /* a + b */
    vsubpd  %xmm1, %xmm0, %xmm3         /* a - b */
    vmovupd %xmm2, (%rcx, %r12, 16)
    vmovupd %xmm3, 16(%rcx, %r12, 16)
    incq    %r12
    cmpq    %rax, %r12
    jl      .L_block1_loop
    jmp     .L_next_stage

.L_block_done:
    /* Next block */
    addq    %r14, %r8                   /* block_start += block_size */
    cmpq    %rbx, %r8
    jl      .L_block_loop

.L_next_stage:
    /* Prepare next stage */
    shlq    $1, %r14                    /* block_size *= 2 */
    shlq    $1, %r15                    /* half_block *= 2 */
    shrq    $1, %r10                    /* twiddle_stride /= 2 */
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
