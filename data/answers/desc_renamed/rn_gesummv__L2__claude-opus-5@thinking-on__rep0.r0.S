/* combo_matvec: out = a1*P*xv + b2*Q*xv
 *
 * void combo_matvec(double *out,      // rdi
 *                   const double *Q,  // rsi
 *                   double b2,        // xmm0
 *                   long n,           // rdx
 *                   double *work,     // rcx
 *                   const double *P,  // r8
 *                   double a1,        // xmm1
 *                   const double *xv) // r9
 *
 * Matrices are column-major (n x n): element (i,j) at j*n + i.
 *
 * Strategy:
 *   out  = Q * xv      (column gaxpy, contiguous accesses)
 *   work = P * xv      (column gaxpy)
 *   out  = a1*work + b2*out
 *
 * Register usage inside the kernels:
 *   rdx = n, r11 = n*8 (bytes per column), rbx = r11 & -64 (64B main part)
 *   rax = byte offset within column, r10 = column index j
 *   ymm4 = broadcast xv[j], ymm2 = 0.0, ymm6/ymm7 = data
 */

	.text

/* ---- macro: dst[0..n-1] = mat * xv  (mat register is clobbered) ---- */
.macro	MATVEC dst, mat
	/* zero dst */
	vxorpd	%xmm2, %xmm2, %xmm2
	xor	%rax, %rax
	test	%rbx, %rbx
	jz	2f
1:	vmovupd	%ymm2, (\dst,%rax)
	vmovupd	%ymm2, 32(\dst,%rax)
	add	$64, %rax
	cmp	%rbx, %rax
	jb	1b
2:	cmp	%r11, %rax
	jae	4f
3:	vmovsd	%xmm2, (\dst,%rax)
	add	$8, %rax
	cmp	%r11, %rax
	jb	3b
4:
	/* loop over columns j = 0 .. n-1 */
	xor	%r10, %r10
5:	vbroadcastsd (%r9,%r10,8), %ymm4	/* xv[j] */
	xor	%rax, %rax
	test	%rbx, %rbx
	jz	7f
6:	vmovupd	(\mat,%rax), %ymm6
	vmovupd	32(\mat,%rax), %ymm7
	vmulpd	%ymm4, %ymm6, %ymm6
	vmulpd	%ymm4, %ymm7, %ymm7
	vaddpd	(\dst,%rax), %ymm6, %ymm6
	vaddpd	32(\dst,%rax), %ymm7, %ymm7
	vmovupd	%ymm6, (\dst,%rax)
	vmovupd	%ymm7, 32(\dst,%rax)
	add	$64, %rax
	cmp	%rbx, %rax
	jb	6b
7:	cmp	%r11, %rax
	jae	9f
8:	vmovsd	(\mat,%rax), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	(\dst,%rax), %xmm6, %xmm6
	vmovsd	%xmm6, (\dst,%rax)
	add	$8, %rax
	cmp	%r11, %rax
	jb	8b
9:	add	%r11, \mat			/* advance to next column */
	inc	%r10
	cmp	%rdx, %r10
	jl	5b
.endm

	.globl	combo_matvec
	.type	combo_matvec, @function
combo_matvec:
	push	%rbx

	test	%rdx, %rdx
	jle	.Lret

	mov	%rdx, %r11
	shl	$3, %r11			/* n*8 bytes */
	mov	%r11, %rbx
	and	$-64, %rbx			/* bytes handled by 8-double blocks */

	/* out  = Q * xv */
	MATVEC	%rdi, %rsi
	/* work = P * xv */
	MATVEC	%rcx, %r8

	/* out = a1*work + b2*out */
	vbroadcastsd %xmm1, %ymm8		/* a1 */
	vbroadcastsd %xmm0, %ymm9		/* b2 */
	xor	%rax, %rax
	test	%rbx, %rbx
	jz	.Lc2
.Lc1:
	vmovupd	(%rcx,%rax), %ymm6
	vmovupd	32(%rcx,%rax), %ymm7
	vmulpd	%ymm8, %ymm6, %ymm6
	vmulpd	%ymm8, %ymm7, %ymm7
	vmovupd	(%rdi,%rax), %ymm10
	vmovupd	32(%rdi,%rax), %ymm11
	vmulpd	%ymm9, %ymm10, %ymm10
	vmulpd	%ymm9, %ymm11, %ymm11
	vaddpd	%ymm10, %ymm6, %ymm6
	vaddpd	%ymm11, %ymm7, %ymm7
	vmovupd	%ymm6, (%rdi,%rax)
	vmovupd	%ymm7, 32(%rdi,%rax)
	add	$64, %rax
	cmp	%rbx, %rax
	jb	.Lc1
.Lc2:
	cmp	%r11, %rax
	jae	.Lret
.Lc3:
	vmovsd	(%rcx,%rax), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vmovsd	(%rdi,%rax), %xmm7
	vmulsd	%xmm0, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, (%rdi,%rax)
	add	$8, %rax
	cmp	%r11, %rax
	jb	.Lc3

.Lret:
	vzeroupper
	pop	%rbx
	ret
	.size	combo_matvec, .-combo_matvec
	.section	.note.GNU-stack,"",@progbits
