.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    /* Save callee-saved register */
    pushq   %r12

    /* Arguments:
       rdi = n
       xmm0 = alpha
       xmm1 = beta
       rsi = A
       rdx = B
       rcx = tmp
       r8  = x
       r9  = y
    */

    /* r10 = n */
    movq    %rdi, %r10
    /* rdi = row_stride = n*8 */
    leaq    (%r10,%r10,4), %rdi
    leaq    (%rdi,%rdi), %rdi
    leaq    (%rdi,%rdi), %rdi      /* *8 = n*8*8? Wait: n*8 bytes. n in r10. row_stride = n*8 */
    /* Actually simpler: */
    movq    %r10, %rdi
    shlq    $3, %rdi               /* rdi = n * 8 (row stride in bytes) */

    /* r12 = n_div4 */
    movq    %r10, %r12
    shrq    $2, %r12               /* r12 = n/4 */

    /* ---------- Step 1: tmp = A * x ---------- */
    xorq    %r11, %r11             /* r11 = i = 0 */
    /* rsi = A (base), rcx = tmp, r8 = x */

.outer_loop_A:
    vxorpd  %ymm4, %ymm4, %ymm4    /* clear accumulator */
    xorq    %rax, %rax             /* rax = byte offset */

.vec_loop_A:
    cmpq    %r12, %rax
    jge     .vec_done_A
    vmovupd (%rsi,%rax), %ymm5     /* load 4 doubles from A row */
    vmovupd (%r8,%rax), %ymm6      /* load 4 doubles from x */
    vmulpd  %ymm6, %ymm5, %ymm5    /* ymm5 = A * x */
    vaddpd  %ymm5, %ymm4, %ymm4    /* accumulate */
    addq    $32, %rax              /* advance by 32 bytes (4 doubles) */
    jmp     .vec_loop_A

.vec_done_A:
    /* Horizontal sum of ymm4 -> xmm7 */
    vextractf128 $1, %ymm4, %xmm5  /* high 128 bits */
    vaddpd  %xmm5, %xmm4, %xmm4    /* add high to low */
    vhaddpd %xmm4, %xmm4, %xmm4    /* horizontal add within xmm4 */
    vmovsd  %xmm4, %xmm7           /* low 64 bits hold total sum */

    /* Scalar remainder loop */
    /* rax is now byte offset = n_div4 * 32 = n_div4 * 4 * 8 */
    /* element index = rax / 8 */
    shrq    $3, %rax               /* rax = element index */

.scalar_loop_A:
    cmpq    %r10, %rax
    jge     .scalar_done_A
    movsd   (%rsi,%rax,8), %xmm5   /* A[i*n + rax] */
    movsd   (%r8,%rax,8), %xmm6    /* x[rax] */
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm7
    incq    %rax
    jmp     .scalar_loop_A

.scalar_done_A:
    movsd   %xmm7, (%rcx,%r11,8)   /* tmp[i] = sum */

    incq    %r11
    addq    %rdi, %rsi             /* advance A_row_ptr by row_stride */
    cmpq    %r10, %r11
    jl      .outer_loop_A

    /* ---------- Step 2: y = alpha*tmp + beta*B*x ---------- */
    movq    %rdx, %rsi             /* rsi = B_row_ptr = B base */
    xorq    %r11, %r11             /* i = 0 */
    /* r10 = n, r12 = n_div4, rdi = row_stride, rcx = tmp, r8 = x, r9 = y */
    /* xmm0 = alpha, xmm1 = beta */

.outer_loop_B:
    movsd   (%rcx,%r11,8), %xmm7   /* tmp_i */
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %rax, %rax

.vec_loop_B:
    cmpq    %r12, %rax
    jge     .vec_done_B
    vmovupd (%rsi,%rax), %ymm5     /* load 4 doubles from B row */
    vmovupd (%r8,%rax), %ymm6      /* load 4 doubles from x */
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $32, %rax
    jmp     .vec_loop_B

.vec_done_B:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovsd  %xmm4, %xmm8           /* sum_b */

    shrq    $3, %rax               /* element index for remainder */

.scalar_loop_B:
    cmpq    %r10, %rax
    jge     .scalar_done_B
    movsd   (%rsi,%rax,8), %xmm5   /* B[i*n + rax] */
    movsd   (%r8,%rax,8), %xmm6    /* x[rax] */
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm8
    incq    %rax
    jmp     .scalar_loop_B

.scalar_done_B:
    /* y_i = alpha * tmp_i + beta * sum_b */
    mulsd   %xmm0, %xmm7           /* alpha * tmp_i */
    mulsd   %xmm1, %xmm8           /* beta * sum_b */
    addsd   %xmm8, %xmm7
    movsd   %xmm7, (%r9,%r11,8)    /* y[i] */

    incq    %r11
    addq    %rdi, %rsi             /* advance B_row_ptr */
    cmpq    %r10, %r11
    jl      .outer_loop_B

    /* Restore callee-saved register and return */
    popq    %r12
    ret

.size gesummv, .-gesummv
