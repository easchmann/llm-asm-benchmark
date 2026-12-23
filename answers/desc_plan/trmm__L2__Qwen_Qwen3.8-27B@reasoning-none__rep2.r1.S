	.text
	.globl trmm
	.type trmm, @function

trmm:
	pushq	%rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	movq	%rsp, %rbp

	/* Load arguments */
	movq	%rdi, %rbx      /* m */
	movq	%rsi, %r12      /* n */
	movq	%rcx, %r13      /* A pointer */
	movq	%r8, %r11       /* B pointer */

	/* Load alpha into YMM register (broadcast) */
	vmovsd	(%rdx), %xmm0
	vbroadcastsd %xmm0, %ymm0   /* ymm0 = alpha broadcast */

	/* Compute n_vec (largest multiple of 4 <= n) and n_rem */
	movq	%r12, %r10
	andq	$-4, %r10            /* r10 = n_vec */
	movq	%r12, %rax
	subq	%r10, %rax
	movq	%rax, %r9            /* r9 = n_rem (0..3) */

	/* Outer loop: i from 0 to m-1 */
	movq	$0, %r14            /* i = 0 */

L.outer_loop:
	cmpq	%rbx, %r14
	jge	L.done

	/* Compute B[i] address: B + i * n * 8 */
	movq	%r14, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%r11,%rax), %rcx    /* rcx = B + i*n*8 = B[i] */

	/* Initialize accumulators */
	vxorpd	%ymm1, %ymm1, %ymm1   /* acc_vec = 0 */
	vxorpd	%xmm2, %xmm2, %xmm2   /* acc_rem = 0 */

	/* acc_vec += alpha * B[i][0..n_vec-1] */
	cmpq	$0, %r10
	je	L.skip_init_vec
	movq	%rcx, %r8
	movq	%r10, %r15
	jmp	L.init_vec_test

L.init_vec_body:
	vmovupd	(%r8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$32, %r8
	addq	$4, %r15

L.init_vec_test:
	cmpq	%r10, %r15
	jl	L.init_vec_body

L.skip_init_vec:
	/* acc_rem += alpha * B[i][n_vec..n-1] */
	cmpq	$0, %r9
	je	L.skip_init_rem
	movq	%r10, %rax
	shlq	$3, %rax
	leaq	(%rcx,%rax), %r8     /* r8 = B[i] + n_vec*8 */
	/* n_rem is 1, 2, or 3 */
	cmpq	$1, %r9
	je	L.init_rem_1
	cmpq	$2, %r9
	je	L.init_rem_2
L.init_rem_3:
	vmovlpd	(%r8), %xmm4
	vmovsd	16(%r8), %xmm5
	vinsertf128 $1, %xmm5, %xmm4, %xmm4
	vmulpd	%ymm0, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	jmp	L.start_inner

L.init_rem_2:
	vmovlpd	(%r8), %xmm4
	vmulpd	%ymm0, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	jmp	L.start_inner

L.init_rem_1:
	vmovsd	(%r8), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	jmp	L.start_inner

L.skip_init_rem:
	jmp	L.start_inner

L.start_inner:
	/* Inner loop: k from i+1 to m-1 */
	/* Set up k = i+1 */
	movq	%r14, %r15
	addq	$1, %r15
	cmpq	%rbx, %r15
	jge	L.store_result   /* if i+1 >= m, skip inner loop */

L.inner_loop:
	/* Compute A[k][i] address: A + k*m*8 + i*8 */
	movq	%r15, %rax
	imulq	%rbx, %rax
	movq	%r14, %rcx
	addq	%rcx, %rax
	shlq	$3, %rax
	leaq	(%r13,%rax), %rcx   /* rcx = &A[k][i] */

	/* Load A[k][i] and broadcast */
	vmovsd	(%rcx), %xmm3
	vbroadcastsd %xmm3, %ymm3

	/* Compute B[k] address: B + k*n*8 */
	movq	%r15, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%r11,%rax), %r8    /* r8 = B[k] */

	/* Process vector part: acc_vec += A[k][i] * B[k][0..n_vec-1] */
	cmpq	$0, %r10
	je	L.inner_skip_vec
	movq	%r8, %rcx
	movq	%r10, %r15
	jmp	L.inner_vec_test

L.inner_vec_body:
	vmovupd	(%rcx), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$32, %rcx
	addq	$4, %r15

L.inner_vec_test:
	cmpq	%r10, %r15
	jl	L.inner_vec_body

L.inner_skip_vec:
	/* Process remainder part: acc_rem += A[k][i] * B[k][n_vec..n-1] */
	cmpq	$0, %r9
	je	L.inner_next_k
	movq	%r10, %rax
	shlq	$3, %rax
	leaq	(%r8,%rax), %rcx    /* rcx = B[k] + n_vec*8 */

	cmpq	$1, %r9
	je	L.inner_rem_1
	cmpq	$2, %r9
	je	L.inner_rem_2
L.inner_rem_3:
	vmovlpd	(%rcx), %xmm4
	vmovsd	16(%rcx), %xmm5
	vinsertf128 $1, %xmm5, %xmm4, %xmm4
	vmulpd	%ymm3, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	jmp	L.inner_next_k

L.inner_rem_2:
	vmovlpd	(%rcx), %xmm4
	vmulpd	%ymm3, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	jmp	L.inner_next_k

L.inner_rem_1:
	vmovsd	(%rcx), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	jmp	L.inner_next_k

L.inner_next_k:
	/* Increment k and check bound */
	addq	$1, %r15
	cmpq	%rbx, %r15
	jl	L.inner_loop

L.store_result:
	/* Store acc_vec to B[i][0..n_vec-1] */
	cmpq	$0, %r10
	je	L.store_rem_only
	movq	%r14, %rax
	imulq	%r12, %rax
	shlq	$3, %rax
	leaq	(%r11,%rax), %rcx   /* rcx = B[i] */
	movq	%r10, %r15
	jmp	L.store_vec_test

L.store_vec_body:
	vmovupd	%ymm1, (%rcx)
	addq	$32, %rcx
	addq	$4, %r15

L.store_vec_test:
	cmpq	%r10, %r15
	jl	L.store_vec_body

L.store_rem_only:
	/* Store acc_rem to B[i][n_vec..n-1] */
	cmpq	$0, %r9
	je	L.outer_next
	movq	%r10, %rax
	shlq	$3, %rax
	leaq	(%rcx,%rax), %rcx   /* rcx = B[i] + n_vec*8 */

	cmpq	$1, %r9
	je	L.store_rem_1
	cmpq	$2, %r9
	je	L.store_rem_2
L.store_rem_3:
	vmovlpd	%xmm2, (%rcx)
	vextractf128 $1, %xmm2, %xmm3
	vmovsd	%xmm3, 16(%rcx)
	jmp	L.outer_next

L.store_rem_2:
	vmovlpd	%xmm2, (%rcx)
	jmp	L.outer_next

L.store_rem_1:
	vmovsd	%xmm2, (%rcx)
	jmp	L.outer_next

L.outer_next:
	/* Increment i and loop */
	addq	$1, %r14
	jmp	L.outer_loop

L.done:
	/* Epilogue */
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size trmm, .-trmm
