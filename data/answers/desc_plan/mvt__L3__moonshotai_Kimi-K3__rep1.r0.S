	.text
	.globl	mvt
	.type	mvt, @function

/* void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Single pass over rows of A:
 *   x1[i] += dot(A[i, :], y_1)
 *   x2[j] += A[i, j] * y_2[i]   for all j
 *
 * Register use inside:
 *   rbx = n
 *   rdi = 8*n (row length in bytes)
 *   rsi = &x1[i], rdx = x2 base, rcx = y_1 base
 *   r8  = &y_2[i], r9 = &A[i, 0]
 *   r10 = i, r11 = j*8, rax = scratch (j*8 + 32)
 *   ymm0 = dot accumulator, ymm1 = broadcast y_2[i]
 */
mvt:
	pushq	%rbx
	movq	%rdi, %rbx		/* rbx = n */
	shlq	$3, %rdi		/* rdi = 8*n */
	xorl	%r10d, %r10d		/* i = 0 */

.Lrow_loop:
	cmpq	%rbx, %r10
	jge	.Ldone

	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulator for x1 dot product */
	vbroadcastsd (%r8), %ymm1	/* all lanes = y_2[i] */

	xorl	%r11d, %r11d		/* byte offset j*8 = 0 */

.Lvec_loop:
	leaq	32(%r11), %rax		/* offset of next 4-double block */
	cmpq	%rdi, %rax
	jg	.Lreduce		/* fewer than 4 doubles remain */

	vmovupd	(%r9,%r11), %ymm2	/* ymm2 = A[i, j..j+3] */
	vmovupd	(%rcx,%r11), %ymm3	/* ymm3 = y_1[j..j+3] */
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0	/* acc += A[i,:] * y_1 */

	vmulpd	%ymm1, %ymm2, %ymm2	/* ymm2 = A[i,:] * y_2[i] */
	vmovupd	(%rdx,%r11), %ymm4	/* ymm4 = x2[j..j+3] */
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdx,%r11)	/* store updated x2 */

	movq	%rax, %r11		/* j*8 += 32 */
	jmp	.Lvec_loop

.Lreduce:
	/* horizontal sum of the four lanes of ymm0 into xmm0[0] */
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0	/* high+low 128-bit halves */
	vpermilpd $1, %xmm0, %xmm2	/* swap the two doubles */
	vaddsd	%xmm2, %xmm0, %xmm0

.Lscalar_loop:
	cmpq	%rdi, %r11
	jge	.Lstore_x1		/* j == n: tail finished */

	vmovsd	(%r9,%r11), %xmm2	/* xmm2 = A[i,j] */
	vmulsd	(%rcx,%r11), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0	/* acc += A[i,j] * y_1[j] */

	vmulsd	(%r8), %xmm2, %xmm2	/* xmm2 = A[i,j] * y_2[i] */
	vaddsd	(%rdx,%r11), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%r11)	/* x2[j] += A[i,j] * y_2[i] */

	addq	$8, %r11
	jmp	.Lscalar_loop

.Lstore_x1:
	vaddsd	(%rsi), %xmm0, %xmm0	/* acc += initial x1[i] */
	vmovsd	%xmm0, (%rsi)

	addq	%rdi, %r9		/* advance to next row of A */
	addq	$8, %rsi		/* advance to next x1 element */
	addq	$8, %r8			/* advance to next y_2 element */
	incq	%r10
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%rbx
	ret

	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
