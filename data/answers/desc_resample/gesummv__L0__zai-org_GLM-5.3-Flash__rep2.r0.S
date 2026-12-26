/* gesummv: y = alpha * (A*x) + beta * (B*x) */

    .text
    .p2align 4
    .globl gesummv
    .type gesummv, @function

/* Register usage:
   rbx = n
   r10 = i
   rsi = A base, rdx = B base
   r15 = x base,   r14 = tmp base
   rax = row A pointer, r11 = row B pointer, r12 = x pointer
   rcx = countdown of remaining elements in row
   r9  = y pointer
   ymm4  = vector accumulator for A-row products
   ymm5  = vector accumulator for B-row products
   xmm2  = scalar accumulator for A-row products (remainder)
   xmm3  = scalar accumulator for B-row products (remainder)
   ymm12 = broadcast alpha, ymm13 = broadcast beta
*/
gesummv:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx              /* n */
    mov %r8, %r15               /* x base */
    mov %rcx, %r14              /* tmp base */

    vbroadcastsd %xmm0, %ymm12  /* alpha in all lanes */
    vbroadcastsd %xmm1, %ymm13  /* beta in all lanes */

    xor %r10, %r10              /* i = 0 */

.Lrow_loop:
    vxorpd %ymm4, %ymm4, %ymm4  /* accA = 0 */
    vxorpd %ymm5, %ymm5, %ymm5  /* accB = 0 */

    mov %r10, %rdi
    imul %rbx, %rdi             /* i * n */
    lea (%rsi,%rdi,8), %rax     /* &A[i*n] */
    lea (%rdx,%rdi,8), %r11     /* &B[i*n] */
    mov %r15, %r12              /* x pointer */
    mov %rbx, %rcx              /* elements remaining in this row */

    /* vectorized main loop: 4 columns at a time */
.Lvec_loop:
    cmp $4, %rcx
    jl .Lvec_done
    vmovupd (%r12), %ymm0       /* x[j..j+3] */
    vmovupd (%rax), %ymm1       /* A[i][j..j+3] */
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r11), %ymm2       /* B[i][j..j+3] */
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm1, %ymm4, %ymm4
    vaddpd %ymm2, %ymm5, %ymm5
    add $32, %rax
    add $32, %r11
    add $32, %r12
    sub $4, %rcx
    jmp .Lvec_loop

.Lvec_done:
    vpxor %xmm2, %xmm2, %xmm2   /* scalar accA = 0 */
    vpxor %xmm3, %xmm3, %xmm3   /* scalar accB = 0 */

    /* scalar remainder loop */
.Lrem_loop:
    test %rcx, %rcx
    jz .Lhsum
    vmovsd (%r12), %xmm6        /* x[j] */
    vmulsd (%rax), %xmm6, %xmm6 /* A[i][j] * x[j] */
    vaddsd %xmm6, %xmm2, %xmm2
    vmovsd (%r11), %xmm7        /* B[i][j] */
    vmulsd (%r12), %xmm7, %xmm7 /* B[i][j] * x[j] */
    vaddsd %xmm7, %xmm3, %xmm3
    add $8, %rax
    add $8, %r11
    add $8, %r12
    dec %rcx
    jnz .Lrem_loop

.Lhsum:
    /* horizontal sum of accA (vector part) */
    vextractf128 $1, %ymm4, %xmm0
    vaddpd %xmm0, %xmm4, %xmm0  /* [v0+v2, v1+v3] */
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0  /* full A-sum (vector part) */
    vaddsd %xmm2, %xmm0, %xmm0  /* + scalar remainder -> tmp[i] */
    vmovsd %xmm0, (%r14)        /* tmp[i] = sum_j A[i][j]*x[j] */
    vmulsd %xmm12, %xmm0, %xmm0 /* alpha * tmp[i] */

    /* horizontal sum of accB (vector part) */
    vextractf128 $1, %ymm5, %xmm1
    vaddpd %xmm1, %xmm5, %xmm1  /* [v0+v2, v1+v3] */
    vpermilpd $1, %xmm1, %xmm6
    vaddsd %xmm6, %xmm1, %xmm1  /* full B-sum (vector part) */
    vaddsd %xmm3, %xmm1, %xmm1  /* + scalar remainder */
    vmulsd %xmm13, %xmm1, %xmm1 /* beta * y[i] */

    vaddsd %xmm1, %xmm0, %xmm0  /* alpha*tmp[i] + beta*y[i] */
    vmovsd %xmm0, (%r9)         /* y[i] */

    add $8, %r9
    add $8, %r14
    inc %r10
    cmp %rbx, %r10
    jl .Lrow_loop

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.Lfunc_end:
    .size gesummv, .Lfunc_end - gesummv

    .section .note.GNU-stack, "", @progbits
