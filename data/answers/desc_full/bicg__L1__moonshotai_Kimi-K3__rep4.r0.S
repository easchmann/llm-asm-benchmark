/* bicg kernel, x86-64 System V ABI, AVX
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
 */
	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	mov	8(%rsp), %r10		/* r (7th argument, passed on stack) */
	push	%rbx
	mov	%rdi, %rbx
	and	$-4, %rbx		/* m4 = m rounded down to a multiple of 4 */

	/* s[0..m) = 0 */
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%eax, %eax		/* j = 0 */
.Lzs_vec:
	cmp	%rbx, %rax
	jae	.Lzs_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	add	$4, %rax
	jmp	.Lzs_vec
.Lzs_scalar:
	cmp	%rdi, %rax
	jae	.Lzs_done
	vmovsd	%xmm0, (%rcx,%rax,8)
	inc	%rax
	jmp	.Lzs_scalar
.Lzs_done:

	xor	%r11d, %r11d		/* i = 0 */
.Lrow:
	/* q[i] = sum_j A[i][j] * p[j] */
	vxorpd	%ymm1, %ymm1, %ymm1	/* vector accumulator */
	xor	%eax, %eax		/* j = 0 */
.Ldot_vec:
	cmp	%rbx, %rax
	jae	.Ldot_hsum
	vmovupd	(%r9,%rax,8), %ymm2
	vmulpd	(%rdx,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	add	$4, %rax
	jmp	.Ldot_vec
.Ldot_hsum:				/* horizontal sum of ymm1 -> xmm1 */
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
.Ldot_scalar:				/* remaining columns */
	cmp	%rdi, %rax
	jae	.Ldot_done
	vmovsd	(%rdx,%rax,8), %xmm2
	vmulsd	(%r9,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	inc	%rax
	jmp	.Ldot_scalar
.Ldot_done:
	vmovsd	%xmm1, (%r8,%r11,8)	/* store q[i] */

	/* s[j] += r[i] * A[i][j] for all j */
	vbroadcastsd	(%r10,%r11,8), %ymm3
	xor	%eax, %eax		/* j = 0 */
.Ls_vec:
	cmp	%rbx, %rax
	jae	.Ls_scalar
	vmovupd	(%rdx,%rax,8), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	(%rcx,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%rcx,%rax,8)
	add	$4, %rax
	jmp	.Ls_vec
.Ls_scalar:
	cmp	%rdi, %rax
	jae	.Ls_done
	vmovsd	(%rdx,%rax,8), %xmm2
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	(%rcx,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx,%rax,8)
	inc	%rax
	jmp	.Ls_scalar
.Ls_done:

	lea	(%rdx,%rdi,8), %rdx	/* advance A to next row (m doubles) */
	inc	%r11
	cmp	%rsi, %r11
	jb	.Lrow

	vzeroupper
	pop	%rbx
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
