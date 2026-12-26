.section .text
.globl bicg
.type bicg, @function
bicg:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r15

    /* Load sixth argument r from stack (after 4 pushes, return address at +32, r at +40) */
    movq    40(%rsp), %r10          /* %r10 = r */

    /* Initialize loop invariants */
    xorq    %rbx, %rbx              /* i = 0 */
    movq    %rdx, %r12              /* row_base = A */
    movq    %rdi, %r15              /* row_stride = m */
    shlq    $3, %r15                /* row_stride = m * 8 (bytes) */
    movq    %rdi, %r13              /* vec_end = m */
    andq    $-4, %r13               /* vec_end = m & ~3 (largest multiple of 4 <= m) */

    /* Zero-initialize s (length m) because its initial contents are undefined */
    vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = 0 */
    xorq    %r11, %r11              /* j = 0 */
.Lzero_vec_loop:
    cmpq    %r13, %r11
    jge     .Lzero_vec_done
    vmovupd %ymm0, (%rcx,%r11,8)    /* store 4 zeros to s */
    addq    $4, %r11
    jmp     .Lzero_vec_loop
.Lzero_vec_done:
.Lzero_scalar_loop:
    cmpq    %rdi, %r11
    jge     .Lzero_scalar_done
    vmovsd  %xmm0, (%rcx,%r11,8)    /* store scalar zero to s */
    incq    %r11
    jmp     .Lzero_scalar_loop
.Lzero_scalar_done:

.Louter_loop:
    cmpq    %rsi, %rbx              /* compare i with n */
    jge     .Louter_done            /* if i >= n, exit */

    /* Broadcast r[i] to all lanes of YMM3 */
    vbroadcastsd  (%r10,%rbx,8), %ymm3

    /* Zero accumulator for q[i] (4 partial sums in YMM0) */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Inner vector loop: process 4 columns at a time */
    xorq    %r11, %r11              /* j = 0 */
.Lvec_loop:
    cmpq    %r13, %r11
    jge     .Lvec_done              /* if j >= vec_end, exit vector loop */

    /* Load 4 elements of p and A */
    vmovupd (%r9,%r11,8), %ymm1     /* p[j:j+3] */
    vmovupd (%r12,%r11,8), %ymm2    /* A[i*m + j : i*m + j+3] */

    /* q_i += A_ij * p_j (vector) */
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    /* s_j += A_ij * r_i (vector) */
    vmulpd  %ymm3, %ymm2, %ymm4
    vmovupd (%rcx,%r11,8), %ymm5    /* load s[j:j+3] */
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%r11,8)    /* store s[j:j+3] */

    addq    $4, %r11
    jmp     .Lvec_loop

.Lvec_done:
    /* Horizontal sum of YMM0 (4 partial sums) into XMM0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[0] = sum of all 4 lanes */

    /* Inner scalar loop: process remainder columns (if m not multiple of 4) */
.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lscalar_done           /* if j >= m, exit scalar loop */

    /* Load scalar p_j and A_ij */
    vmovsd  (%r9,%r11,8), %xmm1
    vmovsd  (%r12,%r11,8), %xmm2

    /* q_i += A_ij * p_j (scalar) */
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    /* s_j += A_ij * r_i (scalar) */
    vmulsd  %xmm3, %xmm2, %xmm4     /* xmm3 holds r_i (low 64 bits of ymm3) */
    vmovsd  (%rcx,%r11,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%r11,8)

    incq    %r11
    jmp     .Lscalar_loop

.Lscalar_done:
    /* Store q[i] */
    vmovsd  %xmm0, (%r8,%rbx,8)

    /* Advance to next row */
    addq    %r15, %r12              /* row_base += row_stride */
    incq    %rbx                    /* i++ */
    jmp     .Louter_loop

.Louter_done:
    /* Clean up AVX/SSE transition */
    vzeroupper

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size bicg, .-bicg
