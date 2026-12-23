	.text
	.globl atax
	.type atax, @function

atax:
	/*
	 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
	 *
	 * System V AMD64 ABI:
	 *   rdi = m
	 *   rsi = n
	 *   rdx = A
	 *   rcx = x
	 *   r8  = y
	 *   r9  = tmp
	 */

	pushq  %rbx
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15
	pushq  %r10
	pushq  %r11

	movq   %rdi, %rbx    /* rbx = m */
	movq   %rsi, %r12    /* r12 = n */
	movq   %rdx, %r13    /* r13 = A */
	movq   %rcx, %r14    /* r14 = x */
	movq   %r8,  %r15    /* r15 = y */
	movq   %r9,  %r10    /* r10 = tmp */

	/* ---------------------------------------------------------
	 * Phase 0: Zero out y[0..n-1]
	 * --------------------------------------------------------- */
	vzeroall                  /* Zero all ymm registers */
	movq     %r12, %r11         /* r11 = n (remaining) */
	movq     %r15, %rax         /* rax = y pointer */

	cmpq     $4, %r11
	jl       .Lzero_y_scalar

.Lzero_y_vec:
	vmovapd  %ymm0, (%rax)
	addq     $32, %rax
	subq     $4, %r11
	cmpq     $4, %r11
	jge      .Lzero_y_vec

.Lzero_y_scalar:
	testq    %r11, %r11
	je       .Lzero_y_done
.Lzero_y_scalar_loop:
	vmovsd   %xmm0, (%rax)
	addq     $8, %rax
	decq     %r11
	testq    %r11, %r11
	jne      .Lzero_y_scalar_loop

.Lzero_y_done:

	/* ---------------------------------------------------------
	 * Outer loop: for i = 0 to m-1
	 * --------------------------------------------------------- */
	movq     $0, %r11            /* i = 0 */

.Louter_loop:
	cmpq     %rbx, %r11          /* compare i with m */
	jge      .Louter_done

	/*
	 * Compute row start: A + i * n * 8
	 * r13 = A, r12 = n, r11 = i
	 * rax = &A[i*n]
	 */
	movq     %r12, %rcx
	imulq    %r11, %rcx          /* rcx = i * n */
	leaq     (%r13, %rcx, 8), %rax  /* rax = A row pointer */

	/* ---------------------------------------------------------
	 * Phase 1: dot product tmp[i] = sum(A[i*n+j] * x[j])
	 * --------------------------------------------------------- */
	vxorpd   %xmm0, %xmm0       /* xmm0 = 0 (accumulator) */
	vbroadcastsd %xmm0, %ymm0   /* ymm0 = [0, 0, 0, 0] */

	movq     %r14, %r8          /* r8 = x pointer */
	movq     %r12, %rcx         /* rcx = n (remaining) */

	cmpq     $4, %rcx
	jl       .Ldot_scalar

.Ldot_vec_loop:
	vmovupd  (%rax), %ymm1       /* ymm1 = A[i*n..+3] */
	vmovupd  (%r8),  %ymm2       /* ymm2 = x[0..3] */
	vfmadd231pd %ymm1, %ymm2, %ymm0  /* ymm0 += ymm1 * ymm2 */
	addq     $32, %rax
	addq     $32, %r8
	subq     $4, %rcx
	cmpq     $4, %rcx
	jge      .Ldot_vec_loop

.Ldot_scalar:
	testq    %rcx, %rcx
	je       .Ldot_reduce

.Ldot_scalar_loop:
	vmovsd   (%rax), %xmm1       /* xmm1 = A[j] */
	vmulsd   (%r8),  %xmm1, %xmm1   /* xmm1 = A[j] * x[j] */
	vaddsd   %xmm1, %xmm0, %xmm0    /* add to low of accumulator */
	addq     $8, %rax
	addq     $8, %r8
	decq     %rcx
	testq    %rcx, %rcx
	jne      .Ldot_scalar_loop

.Ldot_reduce:
	/*
	 * Reduce ymm0 = [a, b, c, d] to scalar a+b+c+d
	 */
	vextractf128 $1, %ymm0, %xmm1   /* xmm1 = [c, d] */
	vaddpd     %xmm1, %xmm0, %xmm0 /* xmm0 = [a+c, b+d] */
	movhlps    %xmm0, %xmm1        /* xmm1 low = b+d */
	vaddsd     %xmm1, %xmm0, %xmm0 /* xmm0 low = sum */

	/* Store to tmp[i] */
	vmovsd     %xmm0, (%r10, %r11, 8)

	/* ---------------------------------------------------------
	 * Phase 2: y[j] += A[i*n+j] * tmp[i]
	 * --------------------------------------------------------- */
	/* Broadcast scalar t_i (in xmm0) to ymm1 */
	vbroadcastsd %xmm0, %ymm1    /* ymm1 = [t, t, t, t] */

	/* Reset pointers */
	movq       %r12, %rcx
	imulq      %r11, %rcx
	leaq       (%r13, %rcx, 8), %rax  /* rax = row start again */
	movq       %r15, %r8              /* r8 = y pointer */
	movq       %r12, %rcx             /* rcx = n */

	cmpq       $4, %rcx
	jl         .Lupd_scalar

.Lupd_vec_loop:
	vmovupd    (%rax), %ymm2       /* ymm2 = A_vec */
	vmovupd    (%r8),  %ymm3       /* ymm3 = y_vec */
	vmulpd     %ymm1, %ymm2, %ymm2 /* ymm2 = t * A_vec */
	vaddpd     %ymm2, %ymm3, %ymm3 /* ymm3 = y_vec + t*A_vec */
	vmovupd    %ymm3, (%r8)        /* store back */
	addq       $32, %rax
	addq       $32, %r8
	subq       $4, %rcx
	cmpq       $4, %rcx
	jge        .Lupd_vec_loop

.Lupd_scalar:
	testq      %rcx, %rcx
	je         .Louter_next

.Lupd_scalar_loop:
	vmovsd     (%rax), %xmm1       /* xmm1 = A[j] */
	vmulsd     %xmm0, %xmm1, %xmm1 /* xmm1 = t * A[j] */
	vaddsd     %xmm1, (%r8), (%r8) /* y[j] += xmm1 */
	addq       $8, %rax
	addq       $8, %r8
	decq       %rcx
	testq      %rcx, %rcx
	jne        .Lupd_scalar_loop

.Louter_next:
	incq       %r11
	jmp        .Louter_loop

.Louter_done:
	/* Restore callee-saved registers */
	popq       %r11
	popq       %r10
	popq       %r15
	popq       %r14
	popq       %r13
	popq       %r12
	popq       %rbx
	ret

	.size atax, .-atax
