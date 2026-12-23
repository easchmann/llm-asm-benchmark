    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    /* System V AMD64 ABI arguments:
       %rdi = n
       %xmm0 = alpha
       %xmm1 = beta
       %rsi = A
       %rdx = B
       %rcx = tmp
       %r8  = x
       %r9  = y
    */

    /* Align the stack to 16 bytes and allocate 32 bytes for alpha/beta
       and alignment. */
    sub $32, %rsp
    vmovsd %xmm0, (%rsp)        /* store alpha at (%rsp) */
    vmovsd %xmm1, 8(%rsp)       /* store beta  at 8(%rsp) */

    /* Save arguments to callee-saved registers so we can freely use
       the caller-saved ones inside the loop. */
    mov %rdi, %r15              /* r15 = n */
    mov %rsi, %r14              /* r14 = A */
    mov %rdx, %r13              /* r13 = B */
    mov %rcx, %r12              /* r12 = tmp */
    mov %r8,  %rbx              /* rbx = x */
    mov %r9,  %rbp              /* rbp = y */

    /* Outer loop over i (rows) */
    vzeroupper                  /* clean encoding before scalar loops */
    xor %r10, %r10              /* i = 0 */
.Louter:
    cmp %r15, %r10
    jge .Ldone_outer

    /* Compute base index i*n and pointers to row i */
    mov %r10, %rax
    imul %r15, %rax             /* rax = i*n */
    lea (%r14, %rax, 8), %rsi   /* rsi = &A[i*n] (row pointer of A) */
    lea (%r13, %rax, 8), %rdx   /* rdx = &B[i*n] (row pointer of B) */

    /* Zero accumulators */
    vxorpd %ymm0, %ymm0, %ymm0 /* accA = 0 (4 doubles) */
    vxorpd %ymm1, %ymm1, %ymm1 /* accB = 0 (4 doubles) */

    /* Inner loop counter setup */
    mov %r15, %rdi              /* rdi = n */
    mov %rbx, %rcx              /* rcx = x pointer */
    mov %rsi, %r8               /* r8  = A row pointer */
    mov %rdx, %r9               /* r9  = B row pointer */

    /* Inner loop unrolled by 4 (vectorized) */
.Linner_vec:
    cmp $4, %rdi
    jl .Linner_scalar_tail

    /* Load 4 x values and broadcast so we can do swizzled dot products */
    vbroadcastsd (%rcx), %ymm2  /* x0 repeated 4 times */
    vbroadcastsd 8(%rcx), %ymm3 /* x1 repeated 4 times */
    vbroadcastsd 16(%rcx), %ymm4 /* x2 repeated 4 times */
    vbroadcastsd 24(%rcx), %ymm5 /* x3 repeated 4 times */

    /* Load 4 A elements */
    vmovupd (%r8), %ymm6
    /* Load 4 B elements */
    vmovupd (%r9), %ymm7

    /* tmp_acc += A[i,j..j+3] * x[j..j+3] */
    vmulpd %ymm6, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0
    vmulpd %ymm6, %ymm3, %ymm3
    vaddpd %ymm0, %ymm3, %ymm0
    vmulpd %ymm6, %ymm4, %ymm4
    vaddpd %ymm0, %ymm4, %ymm0
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm0, %ymm5, %ymm0

    /* y_acc += B[i,j..j+3] * x[j..j+3] */
    vmulpd %ymm7, %ymm2, %ymm2
    vaddpd %ymm1, %ymm2, %ymm1
    vmulpd %ymm7, %ymm3, %ymm3
    vaddpd %ymm1, %ymm3, %ymm1
    vmulpd %ymm7, %ymm4, %ymm4
    vaddpd %ymm1, %ymm4, %ymm1
    vmulpd %ymm7, %ymm5, %ymm5
    vaddpd %ymm1, %ymm5, %ymm1

    add $32, %rcx              /* advance x by 4 doubles */
    add $32, %r8               /* advance A pointer by 4 doubles */
    add $32, %r9               /* advance B pointer by 4 doubles */
    sub $4, %rdi
    jmp .Linner_vec

.Linner_scalar_tail:
    test %rdi, %rdi
    jz .Lfinalize

.Lscalar_loop:
    vmovsd (%rcx), %xmm2        /* x[j] */
    vmovsd (%r8), %xmm3         /* A[i,j] */
    vmovsd (%r9), %xmm4         /* B[i,j] */
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm0, %xmm3, %xmm0
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm1, %xmm4, %xmm1

    add $8, %rcx
    add $8, %r8
    add $8, %r9
    dec %rdi
    jnz .Lscalar_loop

.Lfinalize:
    /* Horizontally sum the vector accumulators */
    /* accA is in ymm0 (4 doubles), accB is in ymm1 */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0 /* xmm0 now has 2 sums */
    vpermilpd $1, %xmm0, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0 /* xmm0[0] = sum of accA */

    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1 /* xmm1 now has 2 sums */
    vpermilpd $1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1 /* xmm1[0] = sum of accB */

    /* y[i] = alpha * tmp_acc + beta * y_acc */
    vmulsd (%rsp), %xmm0, %xmm0 /* multiply by alpha */
    vmulsd 8(%rsp), %xmm1, %xmm1 /* multiply by beta */
    vaddsd %xmm1, %xmm0, %xmm0 /* combine */

    vmovsd %xmm0, (%rbp, %r10, 8) /* store y[i] */

    inc %r10
    jmp .Louter

.Ldone_outer:
    add $32, %rsp
    vzeroupper
    ret

    .section .note.GNU-stack, "", @progbits
