/* call-id: 613481 */
    .text
    .globl  bicg
    .type   bicg, @function

bicg:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* r points to the 7th argument (on stack) */
    movq    56(%rsp), %rbx          /* r */

    /* Copy m and n to caller-saved registers for persistence */
    movq    %rdi, %r10              /* m */
    movq    %rsi, %r11              /* n */

    /* Save original pointers for later use */
    movq    %rdx, %rbp              /* A -> row pointer initially */
    /* rcx = s, r8 = q, r9 = p are kept as is */

    /* ------------------------------------------------------------------
     * Zero the s vector of length m
     * ------------------------------------------------------------------ */
    xorps   %ymm0, %ymm0            /* zero vector */
    movq    %rcx, %rsi              /* temporary s pointer */
    movq    %r10, %rax
    shrq    $2, %rax                /* number of 4-element chunks */
    testq   %rax, %rax
    je      .Lzero_tail

.Lzero_chunk:
    vmovups %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rax
    jnz     .Lzero_chunk

.Lzero_tail:
    movq    %r10, %rax
    andq    $3, %rax                /* remainder m % 4 */
    je      .Lzero_done
    xorps   %xmm1, %xmm1            /* zero scalar */
    movq    %rax, %rsi              /* remainder count */

.Lzero_tail_loop:
    movsd   %xmm1, (%rcx)          /* store zero to s[j] */
    addq    $8, %rcx               /* move to next double */
    decq    %rsi
    jnz     .Lzero_tail_loop

.Lzero_done:
    /* s is zeroed, rcx still points to the beginning of s */

    /* Compute row stride in bytes: m * 8 */
    imulq   $8, %r10, %r13

    /* Main loop over rows i = 0 .. n-1 */
    xorq    %r12, %r12              /* i = 0 */

.Lrow_loop:
    cmpq    %r11, %r12
    jge     .Ldone

    /* broadcast r[i] to all 4 lanes of ymm4 */
    movsd   (%rbx,%r12,8), %xmm0    /* load r[i] */
    vbroadcastsd %xmm0, %ymm4

    /* ymm0 will accumulate dot products for q[i] */
    vxorps  %ymm0, %ymm0, %ymm0

    /* Inner loop over columns, in chunks of 4 */
    movq    %r10, %r15
    shrq    $2, %r15                /* number of 4-element chunks */
    xorq    %r14, %r14              /* j = 0 */

.Lchunk_loop:
    testq   %r15, %r15
    jz      .Ltail

    vmovupd (%rbp,%r14,8), %ymm1    /* a = A[i][j..j+3] */
    vmovupd (%r9,%r14,8), %ymm2     /* p[j..j+3] */

    /* q accumulation */
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    /* s[j..j+3] += r[i] * a */
    vmovupd (%rcx,%r14,8), %ymm3    /* current s */
    vmulpd  %ymm4, %ymm1, %ymm5     /* r[i] * a */
    vaddpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r14,8)

    addq    $4, %r14
    decq    %r15
    jmp     .Lchunk_loop

.Ltail:
    /* Remaining columns: m % 4 */
    movq    %r10, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lrow_done

    xorq    %r15, %r15              /* k = 0 */

.Ltail_loop:
    cmpq    %rax, %r15
    jge     .Lrow_done

    movq    %r14, %rsi
    addq    %r15, %rsi              /* actual column index */

    /* scalar tail operations */
    movsd   (%rbp,%rsi,8), %xmm1    /* a_val */
    movsd   (%r9,%rsi,8), %xmm2     /* p_val */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0            /* accumulate into low lane of ymm0 */

    /* s[j] += r[i] * a_val */
    movsd   (%rcx,%rsi,8), %xmm3
    movsd   (%rbp,%rsi,8), %xmm1    /* reload a_val */
    mulsd   %xmm4, %xmm1            /* r[i] * a_val */
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%rcx,%rsi,8)

    incq    %r15
    jmp     .Ltail_loop

.Lrow_done:
    /* Horizontal sum of ymm0 to get q[i] */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    /* xmm0 = [v0+v2, v1+v3] */
    vshufpd $1, %xmm0, %xmm0, %xmm1 /* xmm1 = [v1+v3, v0+v2] */
    vaddpd  %xmm1, %xmm0, %xmm0    /* low = sum of all 4 */

    /* Store q[i] */
    movsd   %xmm0, (%r8,%r12,8)

    /* Advance row pointer by m*8 bytes */
    addq    %r13, %rbp

    /* Next row */
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   bicg, .-bicg
