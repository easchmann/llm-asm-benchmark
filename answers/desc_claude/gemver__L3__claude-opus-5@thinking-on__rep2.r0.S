/* gemver: x86-64 AT&T syntax, System V ABI, AVX/AVX2 (no FMA, no AVX-512)
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 *   A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
 *   x[i]    += beta * A[j][i] * y[j]      (accumulated over j)
 *   x[i]    += z[i]
 *   w[i]    += alpha * sum_j A[i][j]*x[j]
 *
 * Register map after prologue:
 *   rdi = n          rbp = A (base)     r11 = n*8 (row stride in bytes)
 *   rdx = u1         rcx = v1           r8  = u2        r9  = v2
 *   r12 = w          r13 = x            r14 = y         r15 = z
 *   rbx = current row pointer           rsi = outer counter
 *   rax = inner counter                 r10 = inner loop limit
 *   ymm14 = alpha (broadcast)           ymm15 = beta (broadcast)
 */

	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %r12          /* w */
	movq	64(%rsp), %r13          /* x */
	movq	72(%rsp), %r14          /* y */
	movq	80(%rsp), %r15          /* z */

	testq	%rdi, %rdi
	jle	.Ldone

	/* broadcast alpha and beta into ymm14 / ymm15 */
	vunpcklpd %xmm0, %xmm0, %xmm0
	vinsertf128 $1, %xmm0, %ymm0, %ymm14
	vunpcklpd %xmm1, %xmm1, %xmm1
	vinsertf128 $1, %xmm1, %ymm1, %ymm15

	movq	%rsi, %rbp              /* A base */
	leaq	0(,%rdi,8), %r11        /* n*8 */

/* ------------------------------------------------------------------
 * Phase 1:  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
 * ------------------------------------------------------------------ */
	movq	%rbp, %rbx
	xorl	%esi, %esi
.L1row:
	vbroadcastsd (%rdx), %ymm0              /* u1[i] */
	vbroadcastsd (%r8), %ymm1               /* u2[i] */
	xorl	%eax, %eax
	movq	%rdi, %r10
	andq	$-4, %r10
	jz	.L1tailchk
.L1v:
	vmovupd	(%rcx,%rax,8), %ymm2            /* v1[j..] */
	vmovupd	(%r9,%rax,8), %ymm3             /* v2[j..] */
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmovupd	(%rbx,%rax,8), %ymm4
	vaddpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rbx,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.L1v
.L1tailchk:
	cmpq	%rdi, %rax
	jae	.L1next
.L1s:
	vmovsd	(%rcx,%rax,8), %xmm2
	vmovsd	(%r9,%rax,8), %xmm3
	vmulsd	%xmm0, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	(%rbx,%rax,8), %xmm4
	vaddsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rbx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.L1s
.L1next:
	addq	%r11, %rbx
	addq	$8, %rdx
	addq	$8, %r8
	incq	%rsi
	cmpq	%rdi, %rsi
	jb	.L1row

/* ------------------------------------------------------------------
 * Phase 2:  x[i] += beta * A[j][i] * y[j]   (outer loop over rows j)
 * ------------------------------------------------------------------ */
	movq	%rbp, %rbx
	xorl	%esi, %esi
.L2row:
	vbroadcastsd (%r14,%rsi,8), %ymm1       /* y[j] */
	xorl	%eax, %eax
	movq	%rdi, %r10
	andq	$-4, %r10
	jz	.L2tailchk
.L2v:
	vmovupd	(%rbx,%rax,8), %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2            /* beta * A[j][i] */
	vmulpd	%ymm1, %ymm2, %ymm2             /* * y[j]          */
	vmovupd	(%r13,%rax,8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.L2v
.L2tailchk:
	cmpq	%rdi, %rax
	jae	.L2next
.L2s:
	vmovsd	(%rbx,%rax,8), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r13,%rax,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r13,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.L2s
.L2next:
	addq	%r11, %rbx
	incq	%rsi
	cmpq	%rdi, %rsi
	jb	.L2row

/* ------------------------------------------------------------------
 * Phase 2b: x[i] += z[i]
 * ------------------------------------------------------------------ */
	xorl	%eax, %eax
	movq	%rdi, %r10
	andq	$-4, %r10
	jz	.L2btailchk
.L2bv:
	vmovupd	(%r13,%rax,8), %ymm0
	vaddpd	(%r15,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.L2bv
.L2btailchk:
	cmpq	%rdi, %rax
	jae	.L3start
.L2bs:
	vmovsd	(%r13,%rax,8), %xmm0
	vaddsd	(%r15,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.L2bs

/* ------------------------------------------------------------------
 * Phase 3:  w[i] += alpha * sum_j A[i][j] * x[j]
 * ------------------------------------------------------------------ */
.L3start:
	movq	%rbp, %rbx
	xorl	%esi, %esi
.L3row:
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	xorl	%eax, %eax
	movq	%rdi, %r10
	andq	$-16, %r10
	jz	.L3m4
.L3v16:
	vmovupd	(%rbx,%rax,8), %ymm4
	vmulpd	(%r13,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	32(%rbx,%rax,8), %ymm5
	vmulpd	32(%r13,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	64(%rbx,%rax,8), %ymm6
	vmulpd	64(%r13,%rax,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	96(%rbx,%rax,8), %ymm7
	vmulpd	96(%r13,%rax,8), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$16, %rax
	cmpq	%r10, %rax
	jb	.L3v16
.L3m4:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	movq	%rdi, %r10
	andq	$-4, %r10
	cmpq	%r10, %rax
	jae	.L3red
.L3v4:
	vmovupd	(%rbx,%rax,8), %ymm4
	vmulpd	(%r13,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.L3v4
.L3red:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	cmpq	%rdi, %rax
	jae	.L3fin
.L3s:
	vmovsd	(%rbx,%rax,8), %xmm4
	vmulsd	(%r13,%rax,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	incq	%rax
	cmpq	%rdi, %rax
	jb	.L3s
.L3fin:
	vmulsd	%xmm14, %xmm0, %xmm0            /* alpha * dot */
	vaddsd	(%r12,%rsi,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%rsi,8)
	addq	%r11, %rbx
	incq	%rsi
	cmpq	%rdi, %rsi
	jb	.L3row

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
