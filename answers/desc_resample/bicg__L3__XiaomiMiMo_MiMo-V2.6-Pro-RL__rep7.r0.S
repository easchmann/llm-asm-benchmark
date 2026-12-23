/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is row-major, element (i,j) is A[i*m + j]  (n rows of length m)
 *
 *   s[j] = sum_{i=0..n-1} A[i*m + j] * r[i]      j = 0..m-1
 *   q[i] = sum_{j=0..m-1} A[i*m + j] * p[j]      i = 0..n-1
 *
 * System V AMD64:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 * The two sums are computed in a single fused sweep over the rows of A
 * (both stay sequential in memory): s is zeroed first, then for every
 * row i we add r[i]*A[i][j] to s[j] and accumulate the dot product with
 * p into q[i].  The inner loop is vectorised with AVX (4 doubles).
 */

	.file	"bicg.S"
	.text
	.globl	bicg
	.type	bicg,@function
	.balign	16
bicg:
	movq	8(%rsp), %r11		/* r11 = r (base)                  */

	/* ---------------- s = 0 ------------------------------------ */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
	movq	%rdi, %r10
	shrq	$2, %r10		/* m / 4                           */
	je	.Lzero_tail
.Lzero_vec:
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	decq	%r10
	jnz	.Lzero_vec
.Lzero_tail:
	cmpq	%rdi, %rax
	jae	.Lzero_done
.Lzero_one:
	vmovsd	%xmm0, (%rcx,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Lzero_one
.Lzero_done:

	movq	%rdi, %r10
	andq	$-4, %r10		/* r10 = 4*(m/4), vector limit     */

	/* ---------------- main loop over the rows ------------------- */
	.p2align 4
.Lrow:
	vbroadcastsd	(%r11), %ymm3	/* ymm3 = r[i] in all lanes        */
	vxorpd	%ymm4, %ymm4, %ymm4	/* ymm4 = q[i] accumulator        */
	xorl	%eax, %eax		/* j = 0                          */

	.p2align 4
.Lvec:
	cmpq	%r10, %rax
	jae	.Lvec_end
	vmovupd	(%rdx,%rax,8), %ymm0	/* A[i][j..j+3]                   */
	vmulpd	%ymm3, %ymm0, %ymm1	/* r[i] * A[i][j..]               */
	vmovupd	(%rcx,%rax,8), %ymm2	/* s[j..j+3]                      */
	vaddpd	%ymm2, %ymm1, %ymm2
	vmovupd	%ymm2, (%rcx,%rax,8)	/* s += r[i] * A[i][..]           */
	vmovupd	(%r9,%rax,8), %ymm2	/* p[j..j+3]                      */
	vmulpd	%ymm2, %ymm0, %ymm2
	vaddpd	%ymm4, %ymm2, %ymm4
	addq	$4, %rax
	jmp	.Lvec
.Lvec_end:

	/* remaining 0..3 columns of this row, scalar                  */
	.p2align 4
.Ltail:
	cmpq	%rdi, %rax
	jae	.Ltail_end
	vmovsd	(%rdx,%rax,8), %xmm0	/* a = A[i][j]                    */
	vmulsd	%xmm3, %xmm0, %xmm1	/* r[i] * a                       */
	vmovsd	(%rcx,%rax,8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm2
	vmovsd	%xmm2, (%rcx,%rax,8)	/* s[j] += r[i]*a                 */
	vmovsd	(%r9,%rax,8), %xmm2
	vmulsd	%xmm2, %xmm0, %xmm1	/* a * p[j]                       */
	vaddsd	%xmm1, %xmm4, %xmm4	/* (keeps the rest of ymm4)       */
	addq	$1, %rax
	jmp	.Ltail
.Ltail_end:

	/* horizontal sum of ymm4 -> q[i]                              */
	vhaddpd		%ymm4, %ymm4, %ymm4
	vextractf128	$1, %ymm4, %xmm5
	vaddsd		%xmm5, %xmm4, %xmm0
	vmovsd		%xmm0, (%r8)

	addq	$8, %r8			/* q++                            */
	addq	$8, %r11		/* r++                            */
	leaq	(%rdx,%rdi,8), %rdx	/* A += m (next row)              */
	decq	%rsi
	jnz	.Lrow

	vzeroupper
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
