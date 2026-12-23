/* ---------------------------------------------------------------------------
 * spmv - sparse matrix (CSR format) times dense vector:  y = A * x
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 (Linux):
 *   rdi = nrows      rsi = ncols      rdx = rowptr
 *   rcx = col        r8  = val        r9  = x
 *   y   = 7th argument -> on the stack at 8(%rsp) on entry (incremented
 *   to 16(%rsp) after the single push below).
 *
 * GNU assembler, AT&T syntax.  AVX + AVX2 (gather).  No AVX-512, leaf
 * function, no calls.  Rows with fewer than 4 nonzeros are handled by a
 * plain scalar loop; the rest use a 4-wide vgatherqpd based inner loop.
 * ------------------------------------------------------------------------- */

	.text
	.globl	spmv
	.type	spmv,@function
	.p2align 4
spmv:
	endbr64
	push	%rbx			/* callee-saved slot for y            */
	mov	%rdi, %r10		/* r10 = rows remaining               */
	mov	16(%rsp), %rbx		/* rbx = y (first stack argument)     */
	vpcmpeqd %ymm2, %ymm2, %ymm2	/* ymm2 = all-ones gather mask        */
	test	%r10, %r10
	je	.Ldone

	/* rdx walks down rowptr:  (%rdx) = rowptr[i], 8(%rdx) = rowptr[i+1] */
.Lrow_loop:
	mov	(%rdx), %rax		/* rax = k = rowptr[i]                */
	mov	8(%rdx), %r11		/* r11 = rowptr[i+1] (end of row)     */
	add	$8, %rdx
	mov	%r11, %rsi		/* rsi = number of nonzeros in row    */
	sub	%rax, %rsi
	cmp	$4, %rsi
	jb	.Lscalar_row		/* fewer than 4: scalar loop          */

	/* ---------------- 4-wide vector run (AVX2 gather) ------------------ */
	vxorpd	%ymm0, %ymm0, %ymm0	/* vector accumulator = 0             */
.Lvec_body:
	vmovupd	(%rcx,%rax,8), %ymm3	/* ymm3 = col[k .. k+3]               */
	vgatherqpd %ymm2, (%r9,%ymm3,8), %ymm1 /* ymm1 = x[col[k .. k+3]]   */
	vmulpd	(%r8,%rax,8), %ymm1, %ymm1 /* ymm1 *= val[k .. k+3]         */
	vaddpd	%ymm1, %ymm0, %ymm0	/* acc += ymm1                        */
	add	$4, %rax
	sub	$4, %rsi
	cmp	$4, %rsi
	jae	.Lvec_body		/* while 4 or more remain             */

	/* horizontal reduce:  acc = lane0 + lane1 + lane2 + lane3            */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd $1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	test	%rsi, %rsi		/* leftover 1..3 nonzeros?            */
	je	.Lstore
.Ltail:
	mov	(%rcx,%rax,8), %rdi	/* rdi = col[k]                       */
	vmovsd	(%r9,%rdi,8), %xmm1	/* xmm1 = x[col[k]]                   */
	vmulsd	(%r8,%rax,8), %xmm1, %xmm1 /* *= val[k]                     */
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$1, %rax
	sub	$1, %rsi
	jne	.Ltail
	jmp	.Lstore

	/* --------------- short rows (<4 nonzeros): scalar ------------------ */
.Lscalar_row:
	vxorpd	%xmm0, %xmm0, %xmm0	/* s = 0.0                            */
.Lscalar_loop:
	test	%rsi, %rsi
	je	.Lstore			/* empty row: y[i] = 0.0              */
	mov	(%rcx,%rax,8), %rdi	/* rdi = col[k]                       */
	vmovsd	(%r9,%rdi,8), %xmm1	/* xmm1 = x[col[k]]                   */
	vmulsd	(%r8,%rax,8), %xmm1, %xmm1 /* *= val[k]                     */
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$1, %rax
	sub	$1, %rsi
	jne	.Lscalar_loop

.Lstore:
	vmovsd	%xmm0, (%rbx)		/* y[i] = s                           */
	add	$8, %rbx
	dec	%r10
	jnz	.Lrow_loop

.Ldone:
	vzeroupper
	pop	%rbx
	ret

	.size	spmv,.-spmv
	.section .note.GNU-stack,"",@progbits
