# x86-64 / System V, AT&T syntax (GNU assembler)
#
#   void bicg(long m, long n, const double *A, double *s, double *q,
#             const double *p, const double *r);
#
# A is an n x m matrix stored row-major (element (i,j) = A[i*m + j]).
# The kernel is equivalent to:
#
#   for (i=0;i<m;i++) s[i]=0.0;
#   for (i=0;i<n;i++) {
#       q[i]=0.0;
#       for (j=0;j<m;j++) {
#           s[j] += r[i]*A[i*m+j];
#           q[i] += A[i*m+j]*p[j];
#       }
#   }
#
# Arguments:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
# Register usage inside the row loop:
#   rdi = m (constant)          rsi = row counter (n)
#   rdx = pointer to row i of A rcx = s (base, constant)
#   r8  = q[i] pointer          r9  = p (base, constant)
#   rbx = r[i] pointer (callee saved, pushed)
#   rax = column index j        r10 = 16-wide loop bound (m & ~15)
#   r11 =  4-wide loop bound (m & ~3)
#
#   ymm3          : broadcast of r[i]
#   ymm0/ymm1/ymm2: temporaries (s update, A chunk)
#   ymm4..ymm7    : q[i] partial sums over column blocks
#   ymm8          : q[i] scalar tail accumulator  (NEVER aliased with ymm2!)
#   ymm9/xmm9     : scalar tail temporaries
#
# s[] is updated one element at a time in increasing column order within
# each row, so every s[j] sees exactly the same sequence of additions as
# the reference code.

	.text
	.p2align 6,,63
	.globl	bicg
	.type	bicg, @function
bicg:
	.cfi_startproc

	pushq	%rbx
	.cfi_adjust_cfa_offset 8
	.cfi_offset 3, -16

	movq	16(%rsp), %rbx		/* r (7th argument) */

	vxorpd	%ymm0, %ymm0, %ymm0

	/* ------------------------- zero s[0 .. m-1] ------------------------ */
	movq	%rdi, %rax
	shrq	$3, %rax		/* m / 8 */
	movq	%rcx, %r10
	testq	%rax, %rax
	je	.Ls_scalar
.Ls_block:
	vmovupd	%ymm0, (%r10)
	vmovupd	%ymm0, 32(%r10)
	addq	$64, %r10
	decq	%rax
	jne	.Ls_block
.Ls_scalar:
	movq	%rdi, %rax
	andq	$7, %rax		/* m % 8 */
	je	.Lq_begin
.Ls_word:
	vmovsd	%xmm0, (%r10)
	addq	$8, %r10
	decq	%rax
	jne	.Ls_word

	/* ------------------------- zero q[0 .. n-1] ------------------------ */
.Lq_begin:
	movq	%rsi, %rax
	shrq	$3, %rax		/* n / 8 */
	movq	%r8, %r10
	testq	%rax, %rax
	je	.Lq_scalar
.Lq_block:
	vmovupd	%ymm0, (%r10)
	vmovupd	%ymm0, 32(%r10)
	addq	$64, %r10
	decq	%rax
	jne	.Lq_block
.Lq_scalar:
	movq	%rsi, %rax
	andq	$7, %rax		/* n % 8 */
	je	.Lsetup
.Lq_word:
	vmovsd	%xmm0, (%r10)
	addq	$8, %r10
	decq	%rax
	jne	.Lq_word

	/* --------------------- loop-invariant bounds ---------------------- */
.Lsetup:
	movq	%rdi, %r10
	andq	$-16, %r10		/* j bound for the 16-wide loop */
	movq	%rdi, %r11
	andq	$-4, %r11		/* j bound for the 4-wide loop */

	/* --------------------------- row loop ----------------------------- */
	.p2align 4
.Lrow:
	vbroadcastsd (%rbx), %ymm3	/* r[i] broadcast to 4 lanes */
	vxorpd	%ymm4, %ymm4, %ymm4	/* q partial sums: 4 accumulators */
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
	vxorpd	%ymm8, %ymm8, %ymm8	/* scalar tail accumulator for q */
	xorq	%rax, %rax
	cmpq	%r10, %rax
	jae	.Lv4

	/* 16 doubles per iteration, 4-independent accumulators */
	.p2align 4
.Lv16:
	vmovupd	(%rdx,%rax,8), %ymm0		/* A[i][j..j+3] */
	vmulpd	%ymm3, %ymm0, %ymm2		/* r[i]*A */
	vaddpd	(%rcx,%rax,8), %ymm2, %ymm1	/* s + r[i]*A */
	vmovupd	%ymm1, (%rcx,%rax,8)
	vmulpd	(%r9,%rax,8), %ymm0, %ymm2	/* A*p */
	vaddpd	%ymm2, %ymm4, %ymm4

	vmovupd	32(%rdx,%rax,8), %ymm0
	vmulpd	%ymm3, %ymm0, %ymm2
	vaddpd	32(%rcx,%rax,8), %ymm2, %ymm1
	vmovupd	%ymm1, 32(%rcx,%rax,8)
	vmulpd	32(%r9,%rax,8), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm5, %ymm5

	vmovupd	64(%rdx,%rax,8), %ymm0
	vmulpd	%ymm3, %ymm0, %ymm2
	vaddpd	64(%rcx,%rax,8), %ymm2, %ymm1
	vmovupd	%ymm1, 64(%rcx,%rax,8)
	vmulpd	64(%r9,%rax,8), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6

	vmovupd	96(%rdx,%rax,8), %ymm0
	vmulpd	%ymm3, %ymm0, %ymm2
	vaddpd	96(%rcx,%rax,8), %ymm2, %ymm1
	vmovupd	%ymm1, 96(%rcx,%rax,8)
	vmulpd	96(%r9,%rax,8), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm7, %ymm7

	addq	$16, %rax
	cmpq	%r10, %rax
	jb	.Lv16

	/* 4 doubles per iteration for the remainder that is a multiple of 4 */
.Lv4:
	cmpq	%r11, %rax
	jae	.Lscalar
	.p2align 4
.Lv4_loop:
	vmovupd	(%rdx,%rax,8), %ymm0
	vmulpd	%ymm3, %ymm0, %ymm2
	vaddpd	(%rcx,%rax,8), %ymm2, %ymm1
	vmovupd	%ymm1, (%rcx,%rax,8)
	vmulpd	(%r9,%rax,8), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	addq	$4, %rax
	cmpq	%r11, %rax
	jb	.Lv4_loop

	/* scalar tail: the remaining 0..3 columns */
.Lscalar:
	cmpq	%rdi, %rax
	jge	.Lreduce
	.p2align 4
.Lsc_loop:
	vmovsd	(%rdx,%rax,8), %xmm0		/* a = A[i][j] */
	vmulsd	%xmm3, %xmm0, %xmm9		/* r[i]*a  (xmm3 lane 0 = r[i]) */
	vaddsd	(%rcx,%rax,8), %xmm9, %xmm9	/* s[j] + r[i]*a */
	vmovsd	%xmm9, (%rcx,%rax,8)
	vmulsd	(%r9,%rax,8), %xmm0, %xmm9	/* a*p[j] */
	vaddsd	%xmm9, %xmm8, %xmm8		/* accumulate q tail in ymm8 */
	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.Lsc_loop

	/* ------------------- horizontal sum -> q[i] ----------------------- */
.Lreduce:
	vextractf128 $1, %ymm4, %xmm0
	vaddpd	%xmm4, %xmm0, %xmm0
	vextractf128 $1, %ymm5, %xmm1
	vaddpd	%xmm5, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vextractf128 $1, %ymm6, %xmm1
	vaddpd	%xmm6, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vextractf128 $1, %ymm7, %xmm1
	vaddpd	%xmm7, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0		/* lane 0 = full sum */
	vaddsd	%xmm8, %xmm0, %xmm0		/* + scalar tail sum */
	vmovsd	%xmm0, (%r8)			/* q[i] = ... */

	/* ---------------------- next row of the matrix --------------------- */
	leaq	(%rdx,%rdi,8), %rdx		/* A += m doubles */
	addq	$8, %rbx			/* r++ */
	addq	$8, %r8				/* q++ */
	decq	%rsi				/* --n */
	jne	.Lrow

	popq	%rbx
	.cfi_adjust_cfa_offset -8
	.cfi_restore 3
	ret
	.cfi_endproc
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
