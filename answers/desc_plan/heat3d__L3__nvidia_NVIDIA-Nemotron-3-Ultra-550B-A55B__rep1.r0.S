.section .rodata
    .align 16
two:        .double 2.0
one_eighth: .double 0.125

.section .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Allocate stack frame (128 bytes, 16-byte aligned) */
    subq    $128, %rsp

    /* Save arguments */
    movq    %rdi, %r12        /* r12 = tsteps */
    movq    %rsi, %r13        /* r13 = n */
    movq    %rdx, %r14        /* r14 = A (src initially) */
    movq    %rcx, %r15        /* r15 = B (dst initially) */

    /* Compute strides in bytes */
    movq    %r13, %rax
    imulq   $8, %rax          /* rax = n * 8 = n8 */
    movq    %rax, 0(%rsp)     /* stack[0] = n8 */

    imulq   %r13, %rax        /* rax = n * n8 = n^2 * 8 = n2_8 */
    movq    %rax, 8(%rsp)     /* stack[8] = n2_8 */

    /* Compute loop bounds */
    movq    %r13, %rax
    subq    $2, %rax          /* rax = n - 2 (interior size per dimension) */
    movq    %rax, 32(%rsp)    /* stack[32] = limit = n-2 */

    /* vec_count = (n-2) / 4, rem_count = (n-2) % 4 */
    movq    $4, %rcx
    xorq    %rdx, %rdx
    divq    %rcx              /* rax = vec_count, rdx = rem_count */
    movq    %rax, 16(%rsp)    /* stack[16] = vec_count */
    movq    %rdx, 24(%rsp)    /* stack[24] = rem_count */

    /* Load constants into ymm14 (2.0) and ymm15 (0.125) */
    vbroadcastsd two(%rip), %ymm14
    vbroadcastsd one_eighth(%rip), %ymm15

    /* Time-step counter: 2 * tsteps */
    shlq    $1, %r12          /* r12 = 2 * tsteps */

.time_loop:
    /* Initialize plane bases for i = 1 */
    /* src_im1 (i-1 plane) = src + 0 * n2_8 */
    movq    %r14, %rax
    movq    %rax, 40(%rsp)    /* stack[40] = src_im1 */

    /* src_i (i plane) = src + 1 * n2_8 */
    movq    %r14, %rax
    addq    8(%rsp), %rax     /* + n2_8 */
    movq    %rax, 48(%rsp)    /* stack[48] = src_i */

    /* src_ip1 (i+1 plane) = src + 2 * n2_8 */
    movq    %r14, %rax
    addq    8(%rsp), %rax
    addq    8(%rsp), %rax     /* + 2 * n2_8 */
    movq    %rax, 56(%rsp)    /* stack[56] = src_ip1 */

    /* dst_i (destination i plane) = dst + 1 * n2_8 */
    movq    %r15, %rax
    addq    8(%rsp), %rax     /* + n2_8 */
    movq    %rax, 64(%rsp)    /* stack[64] = dst_i */

    movq    $1, %rbx          /* i = 1 */

.i_loop:
    /* Load plane bases for current i */
    movq    40(%rsp), %r8     /* r8 = src_im1 base */
    movq    48(%rsp), %r9     /* r9 = src_i base */
    movq    56(%rsp), %rax    /* rax = src_ip1 base */
    movq    64(%rsp), %rdx    /* rdx = dst_i base */

    /* Compute row bases for j = 1 */
    /* r8  = src_im1 + n8  -> (i-1, j=1) */
    addq    0(%rsp), %r8      /* + n8 */

    /* r9  = src_i + 0     -> (i, j=0) (already src_i base) */

    /* rsi = src_i + n8    -> (i, j=1) */
    movq    %r9, %rsi
    addq    0(%rsp), %rsi     /* + n8 */

    /* rdi = src_i + 2*n8  -> (i, j=2) */
    movq    %r9, %rdi
    addq    0(%rsp), %rdi
    addq    0(%rsp), %rdi     /* + 2*n8 */

    /* rax = src_ip1 + n8  -> (i+1, j=1) */
    addq    0(%rsp), %rax     /* + n8 */

    /* rdx = dst_i + n8    -> (i, j=1) destination row */
    addq    0(%rsp), %rdx     /* + n8 */

    movq    $1, %rbp          /* j = 1 */

.j_loop:
    /* Save r10 (n8) and r11 (n2_8) across k-loop */
    movq    %r10, 72(%rsp)
    movq    %r11, 80(%rsp)

    /* Vector loop over k */
    movq    16(%rsp), %r10    /* r10 = vec_count (down-counter) */
    movq    $1, %rcx          /* k index (element index, 1-based) */

.vec_loop:
    testq   %r10, %r10
    jz      .vec_end

    decq    %r10

    /* Load 4 doubles (k-1, k, k+1, k+2) from center row (i, j=1) */
    vmovupd (%rsi,%rcx,8), %ymm1          /* center row k   : [rsi + rcx*8] */
    vmovupd -8(%rsi,%rcx,8), %ymm0        /* center row k-1 : [rsi + rcx*8 - 8] */
    vmovupd 8(%rsi,%rcx,8), %ymm2         /* center row k+1 : [rsi + rcx*8 + 8] */

    /* Load neighbors in x (i-1, i+1) and y (j-1, j+1) */
    vmovupd (%r8,%rcx,8), %ymm3           /* src_im1_j (i-1) */
    vmovupd (%r9,%rcx,8), %ymm4           /* src_i_jm1 (j-1) */
    vmovupd (%rdi,%rcx,8), %ymm5          /* src_i_jp1 (j+1) */
    vmovupd (%rax,%rcx,8), %ymm6          /* src_ip1_j (i+1) */

    /* Arithmetic: center = ymm1 */
    vmovapd %ymm1, %ymm7                  /* ymm7 = center */
    vmulpd  %ymm14, %ymm7, %ymm7          /* ymm7 = 2 * center */

    /* x_diff = (i-1) + (i+1) - 2*center */
    vaddpd  %ymm6, %ymm3, %ymm8           /* ymm8 = (i-1) + (i+1) */
    vsubpd  %ymm7, %ymm8, %ymm8           /* ymm8 = x_diff */

    /* y_diff = (j-1) + (j+1) - 2*center */
    vaddpd  %ymm5, %ymm4, %ymm9           /* ymm9 = (j-1) + (j+1) */
    vsubpd  %ymm7, %ymm9, %ymm9           /* ymm9 = y_diff */

    /* z_diff = (k-1) + (k+1) - 2*center */
    vaddpd  %ymm2, %ymm0, %ymm10          /* ymm10 = (k-1) + (k+1) */
    vsubpd  %ymm7, %ymm10, %ymm10         /* ymm10 = z_diff */

    /* sum = x_diff + y_diff + z_diff */
    vaddpd  %ymm9, %ymm8, %ymm11          /* ymm11 = x_diff + y_diff */
    vaddpd  %ymm10, %ymm11, %ymm11        /* ymm11 = sum */

    /* result = center + 0.125 * sum */
    vmulpd  %ymm15, %ymm11, %ymm12        /* ymm12 = 0.125 * sum */
    vaddpd  %ymm1, %ymm12, %ymm13         /* ymm13 = result */

    /* Store result */
    vmovupd %ymm13, (%rdx,%rcx,8)

    addq    $4, %rcx
    jmp     .vec_loop

.vec_end:
    /* Scalar remainder loop */
    movq    24(%rsp), %r11    /* r11 = rem_count */
    testq   %r11, %r11
    jz      .scalar_end

.scalar_loop:
    /* Load scalar values */
    /* center = A[i,j,k] */
    vmovsd  (%rsi,%rcx,8), %xmm0          /* center */

    /* x neighbors */
    vmovsd  (%r8,%rcx,8), %xmm1           /* i-1 */
    vmovsd  (%rax,%rcx,8), %xmm2          /* i+1 */

    /* y neighbors */
    vmovsd  (%r9,%rcx,8), %xmm3           /* j-1 */
    vmovsd  (%rdi,%rcx,8), %xmm4          /* j+1 */

    /* z neighbors */
    vmovsd  -8(%rsi,%rcx,8), %xmm5        /* k-1 */
    vmovsd  8(%rsi,%rcx,8), %xmm6         /* k+1 */

    /* two_center = 2 * center */
    vmulsd  %xmm0, %xmm0, %xmm7           /* center^2? No, need 2*center */
    vaddsd  %xmm0, %xmm0, %xmm7           /* xmm7 = 2 * center */

    /* x_diff = (i-1) + (i+1) - 2*center */
    vaddsd  %xmm2, %xmm1, %xmm8
    vsubsd  %xmm7, %xmm8, %xmm8

    /* y_diff = (j-1) + (j+1) - 2*center */
    vaddsd  %xmm4, %xmm3, %xmm9
    vsubsd  %xmm7, %xmm9, %xmm9

    /* z_diff = (k-1) + (k+1) - 2*center */
    vaddsd  %xmm6, %xmm5, %xmm10
    vsubsd  %xmm7, %xmm10, %xmm10

    /* sum = x_diff + y_diff + z_diff */
    vaddsd  %xmm9, %xmm8, %xmm11
    vaddsd  %xmm10, %xmm11, %xmm11

    /* result = center + 0.125 * sum */
    vmulsd  %xmm11, %xmm11, %xmm12        /* Wait, need 0.125 * sum */
    /* Load 0.125 from constant */
    vmovsd  one_eighth(%rip), %xmm12
    vmulsd  %xmm11, %xmm12, %xmm12        /* xmm12 = 0.125 * sum */
    vaddsd  %xmm0, %xmm12, %xmm13         /* xmm13 = result */

    /* Store */
    vmovsd  %xmm13, (%rdx,%rcx,8)

    incq    %rcx
    decq    %r11
    jnz     .scalar_loop

.scalar_end:
    /* Restore r10, r11 */
    movq    72(%rsp), %r10
    movq    80(%rsp), %r11

    /* Advance row bases for next j */
    addq    %r10, %r8          /* src_im1_j += n8 */
    movq    %rsi, %r9          /* src_i_jm1 = old src_i_j */
    movq    %rdi, %rsi         /* src_i_j = old src_i_jp1 */
    addq    %r10, %rdi         /* src_i_jp1 += n8 */
    addq    %r10, %rax         /* src_ip1_j += n8 */
    addq    %r10, %rdx         /* dst_j += n8 */

    incq    %rbp
    cmpq    32(%rsp), %rbp     /* j <= limit? */
    jle     .j_loop

    /* End of j_loop: advance plane bases for next i */
    /* src_im1 += n2_8 */
    movq    40(%rsp), %rax
    addq    %r11, %rax
    movq    %rax, 40(%rsp)

    /* src_i += n2_8 */
    movq    48(%rsp), %rax
    addq    %r11, %rax
    movq    %rax, 48(%rsp)

    /* src_ip1 += n2_8 */
    movq    56(%rsp), %rax
    addq    %r11, %rax
    movq    %rax, 56(%rsp)

    /* dst_i += n2_8 */
    movq    64(%rsp), %rax
    addq    %r11, %rax
    movq    %rax, 64(%rsp)

    incq    %rbx
    cmpq    32(%rsp), %rbx     /* i <= limit? */
    jle     .i_loop

    /* End of i_loop: swap src and dst for next time step */
    xchgq   %r14, %r15

    decq    %r12
    jnz     .time_loop

    /* Epilogue */
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
