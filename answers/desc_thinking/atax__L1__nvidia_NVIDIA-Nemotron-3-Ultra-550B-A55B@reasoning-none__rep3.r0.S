/* atax.S - matrix transpose times vector times vector (ATA * x) */
.section .text
.global atax
.type atax, @function
.align 16

/* void atax(long m, long n, const double *A, const double *x, double *y, double *tmp) */
/* Arguments:
   rdi = m (rows)
   rsi = n (columns)
   rdx = A (matrix, row-major m x n)
   rcx = x (input vector, n elements)
   r8  = y (output vector, n elements, zeroed then accumulated)
   r9  = tmp (scratch space, m elements) */

atax:
    /* Save callee-saved registers we will use */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to callee-saved registers for safekeeping */
    movq %rdi, %r13       /* r13 = m */
    movq %rsi, %r14       /* r14 = n */
    movq %rdx, %r15       /* r15 = A */
    movq %rcx, %r12       /* r12 = x */
    movq %r8,  %rbx       /* rbx = y */
    /* r9 = tmp (keep in r9) */

    /* ------------------------------------------------------------
     * Phase 1: zero y[0..n-1]
     * ---------------------------------------------------------- */
    testq %r14, %r14
    jle .Lphase1_done     /* n >= 1 guaranteed, but be safe */
    xorq %rax, %rax       /* index j */
    vxorpd %ymm0, %ymm0, %ymm0   /* zero vector */
.Lzero_y_vec:
    cmpq %r14, %rax
    jae .Lzero_y_scalar
    vmovupd %ymm0, (%rbx,%rax,8)
    addq $4, %rax
    jmp .Lzero_y_vec
.Lzero_y_scalar:
    subq $4, %rax
.Lzero_y_scalar_loop:
    cmpq %r14, %rax
    jae .Lphase1_done
    vmovsd %xmm0, (%rbx,%rax,8)
    incq %rax
    jmp .Lzero_y_scalar_loop
.Lphase1_done:

    /* ------------------------------------------------------------
     * Phase 2: compute tmp[i] = sum_j A[i][j] * x[j]  and
     *          accumulate y[j] += A[i][j] * tmp[i]
     * Process rows in chunks of 2 for better ILP and to hide latency.
     * ---------------------------------------------------------- */
    testq %r13, %r13
    jle .Lall_done        /* m >= 1 guaranteed */

    xorq %rax, %rax       /* row index i */
    /* Prefetch first row of A and x */
    prefetcht0 (%r15)
    prefetcht0 (%r12)

.Lrow_loop:
    cmpq %r13, %rax
    jge .Lall_done

    /* ----- load row i ------------------------------------------------ */
    leaq (%r15,%rax,8), %rdi        /* rdi = &A[i* n]  (will scale by n later) */
    imulq %r14, %rax, %rbp          /* rbp = i * n (byte offset = *8 later) */
    leaq (%r15,%rbp,8), %rdi        /* rdi = A + i*n */

    /* Compute tmp[i] = dot(A[i,:], x) */
    vxorpd %ymm1, %ymm1, %ymm1      /* accumulator for dot product */
    xorq %rdx, %rdx                 /* column index j */

.Ldot_vec:
    cmpq %r14, %rdx
    jae .Ldot_scalar
    vmovupd (%rdi,%rdx,8), %ymm2    /* load 4 doubles from A[i][j..j+3] */
    vmovupd (%r12,%rdx,8), %ymm3    /* load 4 doubles from x[j..j+3] */
    vmulpd %ymm3, %ymm2, %ymm2      /* multiply */
    vaddpd %ymm2, %ymm1, %ymm1      /* accumulate */
    addq $4, %rdx
    /* Prefetch next cache lines */
    prefetcht0 64(%rdi,%rdx,8)
    prefetcht0 64(%r12,%rdx,8)
    jmp .Ldot_vec

.Ldot_scalar:
    /* Horizontal sum of ymm1 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    /* Remainder scalar loop */
    subq $4, %rdx
.Ldot_scalar_loop:
    cmpq %r14, %rdx
    jae .Ldot_done
    vmovsd (%rdi,%rdx,8), %xmm2
    vmovsd (%r12,%rdx,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rdx
    jmp .Ldot_scalar_loop

.Ldot_done:
    /* Store tmp[i] */
    vmovsd %xmm1, (%r9,%rax,8)

    /* ----- accumulate y[j] += A[i][j] * tmp[i] ----------------------- */
    /* Broadcast tmp[i] to ymm4 */
    vbroadcastsd (%r9,%rax,8), %ymm4
    xorq %rdx, %rdx                 /* reuse rdx as column index */

.Laccum_vec:
    cmpq %r14, %rdx
    jae .Laccum_scalar
    vmovupd (%rdi,%rdx,8), %ymm2    /* A[i][j..j+3] */
    vmulpd %ymm4, %ymm2, %ymm2      /* * tmp[i] */
    vaddpd (%rbx,%rdx,8), %ymm2, %ymm2  /* + y[j..j+3] */
    vmovupd %ymm2, (%rbx,%rdx,8)    /* store back */
    addq $4, %rdx
    jmp .Laccum_vec

.Laccum_scalar:
    subq $4, %rdx
.Laccum_scalar_loop:
    cmpq %r14, %rdx
    jae .Lnext_row
    vmovsd (%rdi,%rdx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2      /* xmm1 still holds tmp[i] */
    vaddsd (%rbx,%rdx,8), %xmm2, %xmm2
    vmovsd %xmm2, (%rbx,%rdx,8)
    incq %rdx
    jmp .Laccum_scalar_loop

.Lnext_row:
    incq %rax
    /* Prefetch next row */
    leaq (%r15,%rax,8), %rdi
    imulq %r14, %rax, %rbp
    leaq (%r15,%rbp,8), %rdi
    prefetcht0 (%rdi)
    jmp .Lrow_loop

.Lall_done:
    /* Restore registers and return */
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size atax, .-atax
