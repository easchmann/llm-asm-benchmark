/* bicg.S
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * Computes  s = A^T * r   and   q = A * p
 * A is n x m, row-major: A[i*m + j].
 *
 * System V AMD64 ABI:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 * AVX (256-bit) is used for rows with at least 4 columns; the scalar tail
 * handles the remaining columns.  Only caller-saved registers are touched.
 */

	.file	"bicg.S"
	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	movq	8(%rsp), %r10		/* r10 = &r[i] (advances every row) */

	/* r11 = m & -4 : number of columns handled by the vector loops */
	movq	%rdi, %r11
	andq	$-4, %r11

	/* ----------------------------------------------------------
	 * 1. s = 0  (s is undefined on entry, so clear it first)
	 * ---------------------------------------------------------- */
	xorl	%eax, %eax		/* j = 0 */
	vpxor	%ymm0, %ymm0, %ymm0

.Ls_clear_vec:
	cmpq	%r11, %rax
	jge	.Ls_clear_vec_done
	vmovups	%ymm0, (%rcx,%rax,8)	/* s[j..j+3] = 0 */
	addq	$4, %rax
	jmp	.Ls_clear_vec
.Ls_clear_vec_done:

.Ls_clear_sca:
	cmpq	%rdi, %rax
	jge	.Ls_clear_sca_done
	vmovsd	%xmm0, (%rcx,%rax,8)	/* s[j] = 0 */
	incq	%rax
	jmp	.Ls_clear_sca
.Ls_clear_sca_done:

	/* ----------------------------------------------------------
	 * 2. Main loop over the n rows of A
	 *    rdx = pointer to current row, rsi = remaining row count
	 * ---------------------------------------------------------- */
.Lrow:
	vpxor		%ymm2, %ymm2, %ymm2	/* dot accumulator */
	vbroadcastsd	(%r10), %ymm3		/* ymm3 = r[i] repeated 4x */
	xorl		%eax, %eax		/* j = 0 */

	/* vector part: columns 0 .. r11-1 */
.Lrow_vec:
	cmpq	%r11, %rax
	jge	.Lrow_vec_done

	vmovupd		(%rdx,%rax,8), %ymm4		/* ymm4 = A[i][j..j+3] */
	vmulpd		(%r9,%rax,8), %ymm4, %ymm5	/* ymm5 = A * p */
	vaddpd		%ymm5, %ymm2, %ymm2		/* q-partial += A*p */
	vmulpd		%ymm3, %ymm4, %ymm4		/* ymm4 = A * r[i] */
	vmovupd		(%rcx,%rax,8), %ymm5		/* ymm5 = s[j..j+3] */
	vaddpd		%ymm4, %ymm5, %ymm5
	vmovupd		%ymm5, (%rcx,%rax,8)		/* s += A*r[i] */

	addq	$4, %rax
	jmp	.Lrow_vec
.Lrow_vec_done:

	/* reduce the four partial dots in ymm2 down to xmm2[0] */
	vextractf128	$1, %ymm2, %xmm4
	vaddpd		%xmm4, %xmm2, %xmm2		/* [a0+a2, a1+a3, ...] */
	vhaddpd		%xmm2, %xmm2, %xmm2		/* [sum, sum, ...] */

	/* scalar tail: columns r11 .. m-1 */
.Lrow_sca:
	cmpq	%rdi, %rax
	jge	.Lrow_sca_done

	vmovsd		(%rdx,%rax,8), %xmm4		/* xmm4 = A[i][j] */
	vmulsd		(%r9,%rax,8), %xmm4, %xmm5	/* A[i][j]*p[j] */
	vaddsd		%xmm5, %xmm2, %xmm2
	vmulsd		%xmm3, %xmm4, %xmm4		/* A[i][j]*r[i] */
	vmovsd		(%rcx,%rax,8), %xmm5
	vaddsd		%xmm4, %xmm5, %xmm5
	vmovsd		%xmm5, (%rcx,%rax,8)

	incq	%rax
	jmp	.Lrow_sca
.Lrow_sca_done:

	vmovsd	%xmm2, (%r8)			/* q[i] = row dot */

	leaq	(%rdx,%rdi,8), %rdx		/* A -> next row */
	addq	$8, %r10			/* r  -> &r[i+1] */
	addq	$8, %r8				/* q  -> &q[i+1] */
	decq	%rsi
	jnz	.Lrow

	vzeroupper
	ret

	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
