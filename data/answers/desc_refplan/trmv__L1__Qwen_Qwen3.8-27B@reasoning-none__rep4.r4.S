	.text
	.globl trmv
	.type trmv, @function

trmv:
	/*
	 * void trmv(long n, const double *L, const double *x, double *y)
	 *
	 * System V calling convention:
	 *   rdi = n
	 *   rsi = L
	 *   rdx = x
	 *   rcx = y
	 *
	 * Uses:
	 *   r8  = n
	 *   r9  = L base
	 *   r10 = x base
	 *   r11 = y base
	 *   r12 = row stride (8*n)
	 *   r13 = row index i
	 *   rax, rbx, r14, r15, rsi, rdx are used as temporaries
	 *   ymm0 = accumulator, ymm1 = temp
	 */

	movq    %rdi, %r8        /* r8 = n */
	movq    %rsi, %r9        /* r9 = L base */
	movq    %rdx, %r10       /* r10 = x base */
	movq    %rcx, %r11       /* r11 = y base */

	/* row_stride = n * 8 */
	movq    %rdi, %r12
	shlq    $3, %r12         /* r12 = 8*n */

	xorq    %r13, %r13       /* r13 = i = 0 */

.Loop_rows:
	cmpq    %r13, %r8
	jge     .Ldone

	/* row_ptr = L + i * row_stride */
	movq    %r13, %rax
	imulq   %r12, %rax       /* rax = i * 8 * n */
	leaq    (%r9,%rax), %rbx /* rbx = &L[i][0] */

	/* valid_count = i + 1 */
	movq    %r13, %r14
	incl    %r14             /* r14 = i + 1 */

	/* vec_count = (i+1) & ~3 */
	movq    %r14, %r15
	andq    $-4, %r15        /* r15 = vec_count */

	/* Vector part: sum L[i][j]*x[j] for j in [0, vec_count) in chunks of 4 */
	movq    %r15, %rax
	shrq    $2, %rax         /* rax = number of 4-element chunks */

	movq    %rbx, %rsi       /* rsi = &L[i][0] */
	movq    %r10, %rdx       /* rdx = x */

	vzeroall
	vxorps  %ymm0, %ymm0, %ymm0

.Lvec_loop:
	testq   %rax, %rax
	je      .Lvec_done
	vmovupd %ymm1, (%rsi)
	vmulpd  %ymm1, %ymm1, (%rdx)
	vaddpd  %ymm0, %ymm0, %ymm1
	addq    $32, %rsi
	addq    $32, %rdx
	decq    %rax
	jmp     .Lvec_loop

.Lvec_done:
	/* Horizontal reduce ymm0 to scalar in xmm0 */
	vextractf128 $1, %ymm0, %xmm1
	movapd  %xmm0, %ymm0
	addsd   %xmm1, %xmm0
	shufpd  $1, %xmm0, %xmm1
	addsd   %xmm0, %xmm1
	/* xmm1 low double = vector partial sum */

	/* y[i] = vector partial sum */
	movq    %r13, %rax
	shlq    $3, %rax         /* rax = i * 8 */
	leaq    (%r11,%rax), %rax /* rax = &y[i] */
	movsd   %xmm1, (%rax)

	/* Remaining scalar elements: j from vec_count to i */
	movq    %r14, %rcx
	subq    %r15, %rcx       /* rcx = rem_count = i+1 - vec_count */
	testq   %rcx, %rcx
	jz      .Lrow_done

	/* rsi already points to &L[i][vec_count] after vector loop */
	/* rdx already points to &x[vec_count] after vector loop */
	movsd   %xmm0, (%rax)   /* load current y[i] into xmm0 */

.Lscalar_loop:
	testq   %rcx, %rcx
	jz      .Lstore_y
	movsd   %xmm1, (%rsi)
	mulsd   %xmm1, (%rdx)
	addsd   %xmm0, %xmm1
	addq    $8, %rsi
	addq    $8, %rdx
	decq    %rcx
	jmp     .Lscalar_loop

.Lstore_y:
	movsd   %xmm0, (%rax)

.Lrow_done:
	incl    %r13
	jmp     .Loop_rows

.Ldone:
	vzeroall
	ret

	.size trmv, .-trmv
