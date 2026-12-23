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
    /* rdi = row_stride = n*8 (bytes) */
    movq    %r10, %rdi
    shlq    $3, %rdi               

    /* r11 = row index i */
    xorq    %r11, %r11             

    /* ---------- Step 1: tmp = A * x ---------- */
    /* rsi = A_row_ptr, rcx = tmp, r8 = x, r10 = n, rdi = row_stride */

.outer_loop_A:
    vxorpd  %ymm4, %ymm4, %ymm4    /* clear ymm4 accumulator */
    xorq    %rax, %rax             /* rax = byte offset within row */

.vec_loop_A:
    /* Loop while rax < row_stride (n*8) */
    cmpq    %rdi, %rax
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
    movsd   %xmm4, %xmm7           /* low 64 bits hold total sum */

    /* Scalar remainder loop */
    /* rax is byte offset, convert to element index */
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
    /* r10 = n, rdi = row_stride, rcx = tmp, r8 = x, r9 = y */
    /* xmm0 = alpha, xmm1 = beta */

.outer_loop_B:
    movsd   (%rcx,%r11,8), %xmm7   /* tmp_i */
    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %rax, %rax

.vec_loop_B:
    cmpq    %rdi, %rax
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
    movsd   %xmm4, %xmm8           /* sum_b */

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
