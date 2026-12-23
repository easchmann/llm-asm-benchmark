/* lower_bound — vectorized (4-wide, AVX2) branchless binary search per key.

   void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)

   Register map (System V):
     rdi = n        (kept)
     rsi = sorted   (kept)
     rdx = q        (consumed: r12 = q/4 vector chunks, r15 = q & 3 tail keys)
     rcx = keys     (advances 32 bytes per chunk / 8 bytes per tail key)
     r8  = idx      (advances 32 bytes per chunk / 8 bytes per tail key)

   Callee-saved: rbx = fixed inner trip count k = floor(log2 n)+1,
                 r12 = vector chunk counter, r15 = tail key counter,
                 r13, r14 scalar-tail scratches.

   YMM usage:
     ymm0 keys | ymm1 gathered sorted[mid] | ymm2 lo | ymm3 hi | ymm4 mid
     ymm5,ymm10,ymm11 blend temps | ymm6 lane-active | ymm7 clamped gather
     index | ymm8 combined go-right mask | ymm9 gather mask (regenerated
     every iteration) | ymm12 all-ones constant (-1).

   FIX vs previous attempt: VPGATHERQQ zeroes the mask bits of every lane it
   consumes, so ymm9 becomes 0 after each gather.  Previously the "-1"
   constant for the lo update (cand = mid+1) was taken from that same ymm9
   AFTER the gather, making cand = mid and breaking convergence (answers
   came out one too small whenever the search went right).  The all-ones
   constant now lives in a dedicated register ymm12, set once and never
   used as a gather mask, so it cannot be clobbered.
*/
	.text
	.globl lower_bound
	.type  lower_bound, @function
lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* k = floor(log2 n) + 1  (n >= 1, so BSR is well defined) */
	bsrq	%rdi, %rbx
	incq	%rbx

	/* r12 = q/4 (outer chunk count), r15 = q&3 (scalar tail count) */
	movq	%rdx, %r12
	shrq	$2, %r12
	andq	$3, %rdx
	movq	%rdx, %r15

	/* ymm12 = all ones (-1), used only as the arithmetic constant for
	   mid+1 — never as the gather mask, so it survives the gathers. */
	vpcmpeqd	%ymm12, %ymm12, %ymm12

	testq	%r12, %r12
	jz	.Ltail_prep

	/* ---------------- vector loop: 4 independent searches in lockstep --- */
.Lvec_loop:
	vmovdqu		(%rcx), %ymm0		/* keys[4t..4t+3]          */
	vpxor		%xmm2, %xmm2, %xmm2	/* lo = 0                  */
	vmovq		%rdi, %xmm3
	vpbroadcastq	%xmm3, %ymm3		/* hi = n (all lanes)      */
	movl		%ebx, %r11d

.Linner:
	vpcmpeqd	%ymm9, %ymm9, %ymm9	/* gather mask: regenerated every
						   iteration — the previous
						   gather zeroed its used lanes */
	vpsubq		%ymm2, %ymm3, %ymm5	/* hi - lo                 */
	vpsrlq		$1, %ymm5, %ymm5	/* (hi - lo) >> 1          */
	vpaddq		%ymm5, %ymm2, %ymm4	/* mid = lo + (hi-lo)/2    */
	vpcmpgtq	%ymm2, %ymm3, %ymm6	/* active = (hi > lo)      */
	vpand		%ymm6, %ymm4, %ymm7	/* gather idx = mid, or 0 for
						   already-converged lanes
						   (address always valid)   */
	vpgatherqq	%ymm9, (%rsi,%ymm7,8), %ymm1   /* sorted[idx]     */
	vpcmpgtq	%ymm1, %ymm0, %ymm8	/* go-right = key > sorted[mid] */
	vpand		%ymm6, %ymm8, %ymm8	/* & active                */

	/* hi := (mid & ~mask) | (hi & mask) */
	vpandn		%ymm4, %ymm8, %ymm10
	vpand		%ymm8, %ymm3, %ymm11
	vpor		%ymm11, %ymm10, %ymm3

	/* lo := ((mid+1) & mask) | (lo & ~mask);  mid+1 via subtracting -1
	   from ymm12 — NOT from ymm9, which the gather just zeroed. */
	vpsubq		%ymm12, %ymm4, %ymm10
	vpand		%ymm8, %ymm10, %ymm10
	vpandn		%ymm2, %ymm8, %ymm11
	vpor		%ymm11, %ymm10, %ymm2

	decl		%r11d
	jnz		.Linner

	vmovdqu		%ymm2, (%r8)		/* lo == hi after k iters  */
	addq		$32, %rcx
	addq		$32, %r8
	decq		%r12
	jnz		.Lvec_loop

	/* ---------------- scalar tail: q & 3 remaining keys ----------------- */
.Ltail_prep:
	testq	%r15, %r15
	jz	.Ldone

.Ltail_loop:
	movq	(%rcx), %r14		/* key                                */
	xorl	%r9d,  %r9d		/* lo = 0                             */
	movq	%rdi,  %r10		/* hi = n                             */
.Lscalar:
	movq	%r10, %r11
	subq	%r9,  %r11
	shrq	$1,   %r11
	addq	%r9,  %r11		/* mid = lo + (hi-lo)/2               */
	movq	(%rsi,%r11,8), %rax	/* value = sorted[mid]                */
	leaq	1(%r11), %r13		/* mid + 1                            */
	cmpq	%rax, %r14		/* key vs value                       */
	cmovgq	%r13, %r9		/* key >  value: lo = mid + 1         */
	cmovleq %r11, %r10		/* key <= value: hi = mid             */
	cmpq	%r10, %r9
	jb	.Lscalar		/* while lo < hi                      */
	movq	%r9, (%r8)
	addq	$8, %rcx
	addq	$8, %r8
	decq	%r15
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size lower_bound, .-lower_bound
