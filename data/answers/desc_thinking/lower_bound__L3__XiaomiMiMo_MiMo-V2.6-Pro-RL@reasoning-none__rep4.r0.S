/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 * SysV AMD64: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
 * Writes to idx[i] the index (0..n) of the first element of sorted that is
 * >= keys[i], or n when no such element exists.  n,q >= 1.
 */
	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$56, %rsp

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r15		/* sorted */
	movq	%rdx, %r14		/* q */
	movq	%rcx, %rbp		/* keys */
	movq	%r8, %rbx		/* idx */

	movq	%rdi, (%rsp)		/* n   (broadcast source) */
	movq	$1, 8(%rsp)		/* one (broadcast source) */

	/* constants held live across the loops */
	vpcmpeqd	%ymm15, %ymm15, %ymm15	/* all ones */
	vpbroadcastq	8(%rsp), %ymm14		/* [1 1 1 1] */

.Lloop4:
	cmpq	$4, %r14
	jb	.Lscalar

	/* ---- 4 parallel lower-bound searches ---- */
	vmovdqu	(%rbp), %ymm1			/* k0..k3 */
	vpxor	%ymm8, %ymm8, %ymm8		/* lo = 0 */
	vpbroadcastq	(%rsp), %ymm9		/* hi = n */

.Lstep:
	/* active = (hi > lo) */
	vpcmpgtq	%ymm8, %ymm9, %ymm10
	vptest	%ymm10, %ymm10
	jz	.Lnext4

	/* mid = (lo + hi) >> 1 */
	vpaddq	%ymm8, %ymm9, %ymm3
	vpsrlq	$1, %ymm3, %ymm3

	/* vals = sorted[mid0..mid3] : 4 scalar loads, shuffled through stack */
	vmovdqu	%ymm3, 16(%rsp)
	movq	16(%rsp), %rax
	movq	24(%rsp), %rcx
	movq	32(%rsp), %rdx
	movq	40(%rsp), %rsi
	movq	(%r15,%rax,8), %rax
	movq	(%r15,%rcx,8), %rcx
	movq	(%r15,%rdx,8), %rdx
	movq	(%r15,%rsi,8), %rsi
	movq	%rax, 16(%rsp)
	movq	%rcx, 24(%rsp)
	movq	%rdx, 32(%rsp)
	movq	%rsi, 40(%rsp)
	vmovdqu	16(%rsp), %ymm4			/* vals */

	/* cmp = (vals >= key) */
	vpcmpgtq	%ymm4, %ymm1, %ymm2	/* (key > vals) */
	vpxor	%ymm15, %ymm2, %ymm2

	/* mid + 1 */
	vpaddq	%ymm14, %ymm3, %ymm5

	/* keep finished lanes frozen (identity updates) */
	vpand	%ymm2, %ymm10, %ymm11		/* maskA = cmp & active */
	vpxor	%ymm10, %ymm15, %ymm12		/* ~active */
	vpor	%ymm2, %ymm12, %ymm13		/* maskB = cmp | ~active */

	/* hi' = (mid & maskA) | (hi & ~maskA) */
	vpand	%ymm11, %ymm3, %ymm12
	vpandn	%ymm9, %ymm11, %ymm7
	vpor	%ymm12, %ymm7, %ymm9

	/* lo' = (lo & maskB) | ((mid+1) & ~maskB) */
	vpand	%ymm13, %ymm8, %ymm12
	vpandn	%ymm5, %ymm13, %ymm7
	vpor	%ymm12, %ymm7, %ymm8

	jmp	.Lstep

.Lnext4:
	vmovdqu	%ymm8, (%rbx)			/* idx[0..3] = lo[0..3] */
	addq	$32, %rbx
	addq	$32, %rbp
	subq	$4, %r14
	jmp	.Lloop4

	/* ---- scalar tail ---- */
.Lscalar:
	testq	%r14, %r14
	je	.Ldone

.Lone:
	movq	(%rbp), %r13			/* key */
	xorl	%eax, %eax			/* lo = 0 */
	movq	%r12, %rcx			/* hi = n */
.Lbin:
	cmpq	%rax, %rcx			/* while (lo < hi) */
	jbe	.Lfound
	leaq	(%rax,%rcx), %rdx
	shrq	$1, %rdx			/* mid */
	movq	(%r15,%rdx,8), %rdi		/* val */
	cmpq	%r13, %rdi			/* val - key */
	jl	.Llo_up
	movq	%rdx, %rcx			/* hi = mid */
	jmp	.Lbin
.Llo_up:
	leaq	1(%rdx), %rax			/* lo = mid + 1 */
	jmp	.Lbin
.Lfound:
	movq	%rax, (%rbx)			/* idx = lo */
	addq	$8, %rbx
	addq	$8, %rbp
	decq	%r14
	jne	.Lone

.Ldone:
	vzeroupper
	addq	$56, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
