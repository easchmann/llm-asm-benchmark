	.text
	.globl	bicg
	.type	bicg, @function
/*
void bicg(long m, long n, const double *A, double *s, double *q,
          const double *p, const double *r)

rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
*/
bicg:
	/* r10 = r (7th argument, on the stack) */
	movq	8(%rsp), %r10

	/* r11 = m & -4 (vectorized column count) */
	movq	%rdi, %r11
	andq	$-4, %r11

	/* ---- clear s ---- */
	vxorpd	%ymm1, %ymm1, %ymm1	/* ymm1 = 0 */
	xorl	%eax, %eax
.Lclear_vec:
	cmpq	%r11, %rax
	jae	.Lclear_scalar
	vmovupd	%ymm1, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rdi, %rax
	jae	.Lrows
	vmovsd	%xmm1, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lclear_scalar

	/* ---- main row loop (rsi = remaining rows) ---- */
.Lrows:
	xorl	%eax, %eax		/* j = 0 */
	vxorpd	%ymm2, %ymm2, %ymm2	/* q accumulator */
	vbroadcastsd	(%r10), %ymm3	/* ymm3 = r[i] in all lanes */

	/* vector part: j = 0..r11 step 4 */
.Lvec:
	cmpq	%r11, %rax
	jae	.Lreduce
	vmovupd	(%rdx,%rax,8), %ymm4	/* A[i][j..j+3] */
	vmovupd	(%r9,%rax,8), %ymm5	/* p[j..j+3] */
	vmulpd	%ymm5, %ymm4, %ymm6	/* ymm6 = A * p */
	vaddpd	%ymm6, %ymm2, %ymm2	/* q acc += A*p */
	vmulpd	%ymm3, %ymm4, %ymm4	/* ymm4 = A * r[i] */
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)	/* s[j..j+3] += A*r[i] */
	addq	$4, %rax
	jmp	.Lvec

	/* reduce ymm2 to a scalar in xmm2 lane 0 */
.Lreduce:
	vextractf128	$1, %ymm2, %xmm0
	vaddpd	%xmm2, %xmm0, %xmm0	/* (a0+a2, a1+a3) */
	vhaddpd	%xmm0, %xmm0, %xmm2	/* lane0 = full sum */

	/* scalar tail: j = r11..m-1 */
.Ltail:
	cmpq	%rdi, %rax
	jae	.Lstore_q
	vmovsd	(%rdx,%rax,8), %xmm0	/* A[i][j] */
	vmovsd	(%r9,%rax,8), %xmm1	/* p[j] */
	vmulsd	%xmm0, %xmm1, %xmm1	/* xmm1 = A*p */
	vaddsd	%xmm1, %xmm2, %xmm2	/* q[i] += A*p */
	vmulsd	%xmm3, %xmm0, %xmm0	/* xmm0 = A*r[i] */
	vaddsd	(%rcx,%rax,8), %xmm0, %xmm1
	vmovsd	%xmm1, (%rcx,%rax,8)	/* s[j] += A*r[i] */
	addq	$1, %rax
	jmp	.Ltail

.Lstore_q:
	vmovsd	%xmm2, (%r8)		/* q[i] = sum */
	lea	(%rdx,%rdi,8), %rdx	/* next row of A */
	addq	$8, %r10		/* r++ */
	addq	$8, %r8			/* q++ */
	decq	%rsi
	jnz	.Lrows

	vzeroupper
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
