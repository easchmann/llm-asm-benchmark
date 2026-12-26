/*
 * trmv.S — lower-triangular matrix-vector product, row-major L.
 *
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   y[i] = sum_{j=0..i} L[i][j] * x[j]
 *
 * L is n x n, row-major, element (i,j) at L[i*n + j]; only the lower
 * triangle (j <= i) is ever read, so the garbage above the diagonal can
 * never contaminate the result.  x and y have n elements; y is written
 * fully, its initial contents are ignored.
 *
 * System V AMD64:      n = %rdi, L = %rsi, x = %rdx, y = %rcx
 * Instruction set:     AVX (VEX 128/256-bit) only — no AVX-512, no FMA
 * No calls, no stack frame; only caller-saved registers
 * (rax, rcx, rdx, rsi, rdi, r8-r11 and xmm/ymm) are clobbered.
 *
 * Register map:
 *   r8  = n (constant)          rax = p : walks the valid part of a row
 *   rsi = &L[i][0], +8n / row   r10 = q : walks x
 *   rdx = x (constant)          r11 = temp (chunk count / pointer cmp)
 *   rcx = &y[i],     +8 / row   ymm0,ymm1 : two vector accumulators
 *   r9  = exclusive end of the row's valid part (+8n+8 / row)
 *   rdi = rows remaining        xmm6 : scalar accumulator for tail
 *
 * Per row: dot product of L[i][0..i] with x[0..i], processed in 8-double
 * chunks with two independent accumulators, then optionally one final
 * 4-double chunk, then a scalar tail of 0..3 doubles.  The horizontal
 * sum of the accumulators plus the tail sum is stored to y[i].
 */

	.text
	.globl	trmv
	.type	trmv, @function
	.p2align 4
trmv:
	test	%rdi, %rdi		/* guard (spec says n >= 1): n<=0 done  */
	jle	.Ldone

	mov	%rdi, %r8		/* r8 = n, constant                     */
	lea	8(%rsi), %r9		/* r9 = exclusive end of row 0          */

	.p2align 4
.Lrow_loop:
	mov	%rsi, %rax		/* rax = p = &L[i][0]                   */
	mov	%rdx, %r10		/* r10 = q = x                          */
	vxorpd	%ymm0, %ymm0, %ymm0	/* vector accumulator A                 */
	vxorpd	%ymm1, %ymm1, %ymm1	/* vector accumulator B                 */
	vxorpd	%xmm6, %xmm6, %xmm6	/* scalar accumulator for the tail      */

	/* number of 64-byte (8-double) chunks in the valid row prefix */
	mov	%r9, %r11
	sub	%rax, %r11
	shr	$6, %r11
	jz	.Lvec1

.Lvecpair:				/* consume 8 doubles per iteration      */
	vmovupd	(%rax), %ymm2
	vmovupd	(%r10), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2	/* row * x, 4 lanes                     */
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%rax), %ymm2
	vmovupd	32(%r10), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	add	$64, %rax
	add	$64, %r10
	dec	%r11
	jnz	.Lvecpair

.Lvec1:					/* one more full 4-double chunk?        */
	lea	32(%rax), %r11
	cmp	%r9, %r11
	ja	.Ltail			/* fewer than 4 doubles remaining       */
	vmovupd	(%rax), %ymm2
	vmovupd	(%r10), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	add	$32, %rax
	add	$32, %r10

.Ltail:					/* 0..3 doubles left: scalar loop       */
	cmp	%r9, %rax
	jae	.Lrowend
	vmovsd	(%rax), %xmm2
	vmovsd	(%r10), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm6, %xmm6
	add	$8, %rax
	add	$8, %r10
	jmp	.Ltail

.Lrowend:				/* reduce accumulators and store y[i]   */
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0	/* lanes: [a0+a2, a1+a3]                */
	vaddsd	%xmm6, %xmm0, %xmm0	/* fold in scalar tail sum              */
	vhaddpd	%xmm0, %xmm0, %xmm0	/* both lanes = grand total             */
	vmovsd	%xmm0, (%rcx)		/* y[i] = result                        */

	add	$8, %rcx		/* next y element                       */
	lea	(%rsi, %r8, 8), %rsi	/* next row start:  += 8n bytes         */
	lea	(%r9, %r8, 8), %r9	/* next row end:    += 8n bytes         */
	add	$8, %r9			/* ...and one extra double long         */
	dec	%rdi
	jnz	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size	trmv, .-trmv
