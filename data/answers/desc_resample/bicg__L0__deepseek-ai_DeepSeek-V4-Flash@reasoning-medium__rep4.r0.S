/* bicg: void bicg(long m, long n, const double *A,
                  double *s, double *q,
                  const double *p, const double *r) */

    .text
    .globl bicg
    .type bicg, @function
bicg:
    /* Save callee-saved registers. */
    mov 8(%rsp), %rax        /* r pointer (7th arg) */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Move arguments to callee-saved registers. */
    mov %rdi, %r10           /* m */
    mov %rsi, %r11           /* n */
    mov %rdx, %r12           /* A */
    mov %rcx, %r13           /* s */
    mov %r8,  %r14           /* q */
    mov %r9,  %r15           /* p */
    mov %rax, %rbx           /* r */

    /* === Initialize s[0..m-1] = 0.0 === */
    mov %r10, %rax
    mov %r13, %rcx           /* s pointer */
    vxorpd %ymm0, %ymm0, %ymm0   /* zero vector */

    mov %rax, %rdx
    shr $2, %rdx             /* number of 4‑element chunks */
    test %rdx, %rdx
    jz .Lzero_tail

.Lzero_vec_loop:
    vmovupd %ymm0, (%rcx)
    add $32, %rcx
    dec %rdx
    jnz .Lzero_vec_loop

.Lzero_tail:
    mov %rax, %rdx
    and $3, %rdx
    test %rdx, %rdx
    jz .Lzero_done

.Lzero_tail_loop:
    vmovsd %xmm0, (%rcx)
    add $8, %rcx
    dec %rdx
    jnz .Lzero_tail_loop

.Lzero_done:

    /* === Outer loop over i = 0 .. n-1 === */
    xor %r8d, %r8d           /* i = 0 */

.Louter_loop:
    cmp %r11, %r8            /* if i >= n, exit */
    jge .Ldone

    /* Load r[i] */
    vmovsd (%rbx,%r8,8), %xmm2

    /* row_A = A + i * m   (byte address = A + i*m*8) */
    mov %r8, %rax
    imul %r10, %rax          /* i*m */
    lea (%r12,%rax,8), %rcx  /* row_A */

    /* p_ptr = p, j = 0 */
    mov %r15, %r9
    xor %edx, %edx

    /* ymm1 = 0 (q accumulator) */
    vxorpd %ymm1, %ymm1, %ymm1

    /* Process m elements in chunks of 4 */
    mov %r10, %rax
    shr $2, %rax
    test %rax, %rax
    jz .Linner_tail_loop

    mov %rax, %rsi           /* chunk counter */

.Linner_vec_loop:
    vmovupd (%rcx), %ymm3        /* A[row][j]    */
    vmovupd (%r9),  %ymm4        /* p[j]         */

    /* q accumulator */
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    /* s[j] += r[i] * A[row][j] */
    vbroadcastsd %xmm2, %ymm2    /* r[i] replicated */
    vmulpd %ymm3, %ymm2, %ymm6
    vmovupd (%r13,%rdx,8), %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rdx,8)

    /* advance pointers */
    add $32, %rcx
    add $32, %r9
    add $4, %rdx             /* j += 4 */
    dec %rsi
    jnz .Linner_vec_loop

    /* Tail: 0..3 remaining elements */
    mov %r10, %rax
    and $3, %rax
    test %rax, %rax
    jz .Linner_done

    mov %rax, %rsi

.Linner_tail_loop:
    vmovsd (%rcx), %xmm3         /* A[row][j] */
    vmovsd (%r9),  %xmm4         /* p[j]      */

    /* q accumulator */
    vmulsd %xmm3, %xmm4, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1

    /* s[j] += r[i] * A[row][j] */
    vmulsd %xmm3, %xmm2, %xmm6   /* r[i] * A */
    vmovsd (%r13,%rdx,8), %xmm7
    vaddsd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, (%r13,%rdx,8)

    add $8, %rcx
    add $8, %r9
    inc %rdx
    dec %rsi
    jnz .Linner_tail_loop

.Linner_done:
    /* Horizontal sum of ymm1 -> q[i] */
    vmovapd %ymm1, %ymm0
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%r8,8)   /* q[i] = sum */

    inc %r8
    jmp .Louter_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size bicg, .-bicg
