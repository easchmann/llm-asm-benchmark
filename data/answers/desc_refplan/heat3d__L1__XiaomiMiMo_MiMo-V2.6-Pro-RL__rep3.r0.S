/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * x86-64 / Linux / System V ABI, GNU assembler, AT&T syntax.
 * Uses AVX (256 bit) + SSE2 only; no AVX-512, no function calls.
 *
 * Layout: (i,j,k) lives at index (i*n + j)*n + k   (k fastest).
 *
 * Structure: 2*tsteps "half-steps"; rdx = source, rcx = destination,
 * swapped after every half-step (A->B, B->A, ...).  Only interior points
 * (1 <= i,j,k <= n-2) are stored, so all boundaries stay untouched.
 *
 * Real registers:
 *   rdi = remaining half-steps      rsi = n          rdx/rcx = src /dst base
 *   r15 = 8*n*n  (plane stride)     r8 = i           r9 = j     r10 = k
 *   rax = src line (i,j)  r14 = dst line (i,j)
 *   rbp = src line (i+1,j)  rbx = src line (i-1,j)
 *   r13 = src line (i,j+1)  r12 = src line (i,j-1)
 *   ymm15 = 0.125 broadcast
 *
 * The k-partition of the plan (vector end 1 + ((n-2) & -4)) is implemented in
 * the equivalent form: vector part runs while k <= n-5 (k+3 stays interior),
 * scalar part runs while k <= n-2.  Both give exactly floor((n-2)/4) vector
 * iterations followed by the remaining 0..3 scalar elements.
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        addq    %rdi, %rdi                  /* rdi = 2*tsteps half-steps   */
        movq    %rsi, %r15
        imulq   %rsi, %r15                  /* r15 = n*n                    */
        salq    $3, %r15                    /* r15 = 8*n*n  (plane stride)  */
        vbroadcastsd .LC0(%rip), %ymm15     /* 0.125 in every lane          */

.L_half:
        testq   %rdi, %rdi
        jle     .L_done

        movl    $1, %r8d                    /* i = 1                        */
.L_i_loop:
        leaq    -2(%rsi), %r10              /* n-2                          */
        cmpq    %r10, %r8
        jg      .L_i_done

        /* rax = &src[i][1][0] */
        movq    %r8, %rax
        imulq   %r15, %rax
        addq    %rdx, %rax
        leaq    (%rax,%rsi,8), %rax
        /* r14 = &dst[i][1][0] */
        movq    %r8, %r14
        imulq   %r15, %r14
        addq    %rcx, %r14
        leaq    (%r14,%rsi,8), %r14

        movl    $1, %r9d                    /* j = 1                        */
.L_j_loop:
        leaq    -2(%rsi), %r10
        cmpq    %r10, %r9
        jg      .L_j_done

        /* the six pointers for this (i,j) */
        movq    %rsi, %r10
        salq    $3, %r10                    /* 8*n                          */
        leaq    (%rax,%r10), %r13           /* src line (i,j+1)             */
        movq    %rax, %r12
        subq    %r10, %r12                  /* src line (i,j-1)             */
        leaq    (%rax,%r15), %rbp           /* src line (i+1,j)             */
        movq    %rax, %rbx
        subq    %r15, %rbx                  /* src line (i-1,j)             */

        movl    $1, %r10d                   /* k = 1                        */
        movq    %rsi, %r11
        subq    $5, %r11                    /* vector part: k <= n-5        */

.L_k_vec:                                   /* 4 doubles per iteration      */
        cmpq    %r11, %r10
        jg      .L_k_vec_done

        vmovupd (%rax,%r10,8), %ymm0        /* c                            */
        vaddpd  %ymm0, %ymm0, %ymm3         /* 2*c                          */

        vmovupd (%rbp,%r10,8), %ymm1        /* A[i+1][j][k]                 */
        vsubpd  %ymm3, %ymm1, %ymm1
        vmovupd (%rbx,%r10,8), %ymm2        /* A[i-1][j][k]                 */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm7         /* c + 0.125*d_i                */

        vmovupd (%r13,%r10,8), %ymm1        /* A[i][j+1][k]                 */
        vsubpd  %ymm3, %ymm1, %ymm1
        vmovupd (%r12,%r10,8), %ymm2        /* A[i][j-1][k]                 */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm7, %ymm7

        vmovupd 8(%rax,%r10,8), %ymm1       /* A[i][j][k+1]                 */
        vsubpd  %ymm3, %ymm1, %ymm1
        vmovupd -8(%rax,%r10,8), %ymm2      /* A[i][j][k-1]                 */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm7, %ymm7

        vmovupd %ymm7, (%r14,%r10,8)

        addq    $4, %r10
        jmp     .L_k_vec

.L_k_vec_done:
        addq    $3, %r11                    /* r11 = n-2: scalar part       */

.L_k_scalar:                                /* one double per iteration     */
        cmpq    %r11, %r10
        jg      .L_k_scalar_done

        vmovsd  (%rax,%r10,8), %xmm0        /* c                            */
        vaddsd  %xmm0, %xmm0, %xmm3         /* 2*c                          */

        vmovsd  (%rbp,%r10,8), %xmm1
        vsubsd  %xmm3, %xmm1, %xmm1
        vmovsd  (%rbx,%r10,8), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm7

        vmovsd  (%r13,%r10,8), %xmm1
        vsubsd  %xmm3, %xmm1, %xmm1
        vmovsd  (%r12,%r10,8), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm7, %xmm7

        vmovsd  8(%rax,%r10,8), %xmm1
        vsubsd  %xmm3, %xmm1, %xmm1
        vmovsd  -8(%rax,%r10,8), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm7, %xmm7

        vmovsd  %xmm7, (%r14,%r10,8)

        incq    %r10
        jmp     .L_k_scalar

.L_k_scalar_done:
        leaq    (%rax,%rsi,8), %rax         /* next j line of src           */
        leaq    (%r14,%rsi,8), %r14         /* next j line of dst           */
        incq    %r9
        jmp     .L_j_loop

.L_j_done:
        incq    %r8
        jmp     .L_i_loop

.L_i_done:
        xchgq   %rcx, %rdx                  /* swap source and destination  */
        decq    %rdi
        jmp     .L_half

.L_done:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section        .rodata
        .p2align 3
.LC0:
        .double 0.125

        .section        .note.GNU-stack,"",@progbits
