/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * idx[t] gets the first index i for which sorted[i] >= keys[t]
 * (the classical std::lower_bound for a non-decreasing array).
 *
 * System V AMD64 ABI: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 * GNU as, AT&T syntax, x86-64 Linux.  Only SSE2/AVX/AVX2 (no AVX-512).
 *
 * Strategy:
 *   Queries are processed in batches of 32.  For a batch, the binary search
 *   is run "in lockstep" for all 32 keys: each level updates 32 (lo,hi) pairs
 *   which live in the stack arrays lo[32], hi[32], and the four values
 *   sorted[mid] per group are read with AVX2 gathers.  The search needs at
 *   most floor(log2(n)) + 1 levels for every key, and this number is known in
 *   advance, therefore no convergence test is needed inside the level loop:
 *   lanes which already have lo == hi are masked out and all their updates
 *   become no-ops (the gather index is forced to 0 for them so no out of
 *   bounds read can ever happen).
 *   The remainder (< 32 queries) is handled with a plain scalar binary search,
 *   which is also used when the CPU has no AVX2.
 */

	.text

	/* One 4-lane group of one binary search level.
	   looff / hioff : byte offsets of the group's lo[] / hi[] vector in (%rsp)
	   key           : number of the ymm register holding the group's keys  */
	.macro	lb_group looff, hioff, key
	vmovdqu	\looff(%rsp), %ymm0		/* lo                    */
	vmovdqu	\hioff(%rsp), %ymm1		/* hi                    */
	vpsubq	%ymm0, %ymm1, %ymm2		/* hi - lo               */
	vpsrlq	$1, %ymm2, %ymm2		/* (hi - lo) / 2         */
	vpaddq	%ymm2, %ymm0, %ymm2		/* mid                   */
	vpcmpgtq %ymm0, %ymm1, %ymm3		/* active   = (lo < hi)  */
	vpand	%ymm3, %ymm2, %ymm4		/* gather index          */
	vmovdqa	%ymm3, %ymm5			/* gather mask           */
	vpgatherqq %ymm5, (%r13, %ymm4, 8), %ymm6
	vpcmpgtq %ymm6, %ymm\key, %ymm5		/* cond = sorted[mid] < key */
	vpand	%ymm5, %ymm3, %ymm5		/* only live lanes       */
	vpaddq	%ymm7, %ymm2, %ymm4		/* mid + 1               */
	vpblendvb %ymm5, %ymm4, %ymm0, %ymm0	/* lo = cond ? mid+1 : lo */
	vpblendvb %ymm5, %ymm1, %ymm2, %ymm1	/* hi = cond ? hi : mid  */
	vmovdqu	%ymm0, \looff(%rsp)
	vmovdqu	%ymm1, \hioff(%rsp)
	.endm

	.p2align 4
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$520, %rsp		/* lo[32] -> (%rsp), hi[32] -> 256(%rsp) */

	movq	%rdi, %r12		/* n      */
	movq	%rsi, %r13		/* sorted */
	movq	%rdx, %r14		/* q      */
	movq	%rcx, %r15		/* keys   */
	movq	%r8, %r10		/* idx (temporary) */

	/* ---------------- AVX2 availability check ---------------- */
	xorl	%eax, %eax
	cpuid				/* eax = max basic leaf     */
	cmpl	$7, %eax
	jb	.Lno_avx2
	movl	$1, %eax
	xorl	%ecx, %ecx
	cpuid
	andl	$0x18000000, %ecx	/* OSXSAVE (27) | AVX (28) */
	cmpl	$0x18000000, %ecx
	jne	.Lno_avx2
	xorl	%ecx, %ecx
	xgetbv				/* edx:eax = XCR0           */
	andl	$6, %eax		/* XMM (1) and YMM (2)      */
	cmpl	$6, %eax
	jne	.Lno_avx2
	movl	$7, %eax
	xorl	%ecx, %ecx
	cpuid
	testl	$(1 << 5), %ecx		/* AVX2                     */
	jz	.Lno_avx2

	/* ---------------- AVX2 batched binary search ---------------- */
	movq	%r10, %rbx		/* idx pointer              */
	bsrq	%r12, %rbp
	incq	%rbp			/* #levels = floor(log2(n)) + 1 */
	vpbroadcastq .Lonex(%rip), %ymm7	/* ymm7 = {1,1,1,1}     */

.Lbatch:
	cmpq	$32, %r14		/* enough queries left?     */
	jb	.Lavx_tail

	/* lo[] = 0 ; hi[] = n */
	vpxor	%ymm0, %ymm0, %ymm0
	vmovq	%r12, %xmm1
	vpermq	$0, %ymm1, %ymm1	/* ymm1 = n                 */
	xorl	%eax, %eax
.Linit:
	vmovdqu	%ymm0, (%rsp, %rax)	/* lo                       */
	vmovdqu	%ymm1, 256(%rsp, %rax)	/* hi                       */
	addq	$32, %rax
	cmpq	$256, %rax
	jb	.Linit

	/* the 32 keys of this batch */
	vmovdqu	0(%r15), %ymm8
	vmovdqu	32(%r15), %ymm9
	vmovdqu	64(%r15), %ymm10
	vmovdqu	96(%r15), %ymm11
	vmovdqu	128(%r15), %ymm12
	vmovdqu	160(%r15), %ymm13
	vmovdqu	192(%r15), %ymm14
	vmovdqu	224(%r15), %ymm15

	movq	%rbp, %r11		/* level counter            */
.Llevel:
	lb_group 0,   256, 8
	lb_group 32,  288, 9
	lb_group 64,  320, 10
	lb_group 96,  352, 11
	lb_group 128, 384, 12
	lb_group 160, 416, 13
	lb_group 192, 448, 14
	lb_group 224, 480, 15
	decq	%r11
	jnz	.Llevel

	/* store the 32 lower bounds */
	xorl	%eax, %eax
.Lstore:
	vmovdqu	(%rsp, %rax), %ymm0
	vmovdqu	%ymm0, (%rbx, %rax)
	addq	$32, %rax
	cmpq	$256, %rax
	jb	.Lstore

	addq	$256, %r15		/* keys += 32               */
	addq	$256, %rbx		/* idx  += 32               */
	subq	$32, %r14		/* q    -= 32               */
	cmpq	$32, %r14
	jae	.Lbatch

.Lavx_tail:
	vzeroupper
	jmp	.Lscalar

.Lno_avx2:
	movq	%r10, %rbx		/* idx pointer (linear path)*/

	/* ---------------- scalar binary search ---------------- */
.Lscalar:
	testq	%r14, %r14
	jz	.Ldone
.Lquery:
	movq	(%r15), %rdx		/* key                      */
	addq	$8, %r15
	xorl	%esi, %esi		/* lo = 0                   */
	movq	%r12, %rcx		/* hi = n                   */
.Lsearch:
	movq	%rcx, %rax
	subq	%rsi, %rax		/* hi - lo                  */
	shrq	$1, %rax		/* (hi - lo) / 2            */
	addq	%rsi, %rax		/* mid                      */
	movq	(%r13, %rax, 8), %r8	/* sorted[mid]              */
	leaq	1(%rax), %r10		/* mid + 1                  */
	cmpq	%rdx, %r8		/* sorted[mid] ? key        */
	cmovl	%r10, %rsi		/* < : lo = mid + 1         */
	cmovge	%rax, %rcx		/* >=: hi = mid             */
	cmpq	%rsi, %rcx		/* hi - lo                  */
	ja	.Lsearch
	movq	%rsi, (%rbx)		/* idx[t] = lo              */
	addq	$8, %rbx
	decq	%r14
	jnz	.Lquery

.Ldone:
	addq	$520, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	lower_bound, .-lower_bound

	.section	.rodata
	.p2align 5
.Lonex:
	.quad	1
	.quad	1
	.quad	1
	.quad	1

	.section	.note.GNU-stack,"",@progbits
