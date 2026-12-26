/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * For each key k, write into idx[t] the first index i with sorted[i] >= k,
 * or n if no such index exists.
 *
 * Strategy (see the plan): four keys are processed at once, running four
 * independent binary searches side by side in the four 64-bit lanes of an
 * AVX2 register.  Each lane keeps its own lo/hi pair and reads sorted[mid]
 * individually, so no ragged vectorization of "sorted" is needed at all.
 * The remaining q % 3 keys are handled by a scalar tail loop.
 *
 * Stack frame (64 bytes after the 5 callee-saved pushes):
 *   0..31(%rsp)    scratch: the four mids, then the four fetched values
 *   32(%rsp)       qword 1                 (for vpbroadcastq)
 *   40(%rsp)       qword n                 (for vpbroadcastq)
 *   48(%rsp)       dword tail count = q & 3
 *   56(%rsp)       dword IT = floor(log2 n) + 1
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
	.p2align 4
lower_bound:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	/* --- argument shuffling ------------------------------------------ */
	movq	%rdi, %r12		/* r12 = n          */
	movq	%rsi, %r13		/* r13 = sorted     */
	movq	%rcx, %r14		/* r14 = keys       */
	movq	%r8, %r15		/* r15 = idx        */

	movq	$1, 32(%rsp)		/* constant 1 */
	movq	%rdi, 40(%rsp)		/* broadcast source for n */

	movl	%edx, %eax
	andl	$3, %eax
	movl	%eax, 48(%rsp)		/* tail count = q & 3 */

	shrq	$2, %rdx		/* groups = q >> 2 */

	bsrq	%rdi, %rax		/* n >= 1, so this is defined */
	incl	%eax
	movl	%eax, 56(%rsp)		/* IT = floor(log2 n) + 1 */

	movq	%rdx, %rbx		/* group counter */
	vpbroadcastq 32(%rsp), %ymm8	/* ymm8 = 1, stays constant */

	testq	%rbx, %rbx
	je	.Ltail

	.p2align 4
.Lvgroup:
	/* -------------------------------------------------------------- */
	vmovdqu	(%r14), %ymm0		/* the four keys                    */
	vpxor	%ymm1, %ymm1, %ymm1	/* LO = 0                           */
	vpbroadcastq 40(%rsp), %ymm2	/* HI = n                           */
	movl	56(%rsp), %r11d		/* iteration counter                */

	.p2align 4
.Lvstep:
	/* MID = LO + ((HI - LO) >> 1)                                    */
	vpsubq	%ymm1, %ymm2, %ymm5	/* HI - LO                          */
	vpsrlq	$1, %ymm5, %ymm5
	vpaddq	%ymm1, %ymm5, %ymm4	/* MID                              */

	/* Lanes with HI == LO already hold the answer; they are frozen    */
	/* and their load index is forced to 0, so we never touch          */
	/* sorted[n] even when the answer is n.                           */
	vpcmpgtq %ymm1, %ymm2, %ymm7	/* ACTIVE = (HI > LO)               */
	vpand	%ymm7, %ymm4, %ymm4	/* MID, 0 on frozen lanes           */

	/*
	 * Load sorted[MID] for the four lanes.  The four scattered 64-bit
	 * loads are staged through the stack scratch and reloaded in one
	 * unaligned vector load.  An AVX2 gather performs this in a single
	 * instruction; this scalar sequence keeps the file independent of
	 * assembler-specific gather operand spelling (plan fallback).
	 */
	vmovdqu	%ymm4, 0(%rsp)
	movq	0(%rsp), %rax
	movq	8(%rsp), %r8
	movq	16(%rsp), %rdx
	movq	24(%rsp), %rdi
	movq	(%r13,%rax,8), %rax
	movq	(%r13,%r8,8), %r8
	movq	(%r13,%rdx,8), %rdx
	movq	(%r13,%rdi,8), %rdi
	movq	%rax, 0(%rsp)
	movq	%r8, 8(%rsp)
	movq	%rdx, 16(%rsp)
	movq	%rdi, 24(%rsp)
	vmovdqu	0(%rsp), %ymm5		/* VAL                              */

	/* Masked updates (branchless, lane-selective).                    */
	vpcmpgtq %ymm5, %ymm0, %ymm6	/* CMP = (key > VAL)                */
	vpaddq	%ymm8, %ymm4, %ymm3	/* MID + 1                          */
	vpand	%ymm7, %ymm6, %ymm9	/* lo mask = CMP & ACTIVE           */
	vpandn	%ymm7, %ymm6, %ymm10	/* hi mask = (~CMP) & ACTIVE        */

	vpxor	%ymm1, %ymm3, %ymm11	/* LO ^ (MID+1)                     */
	vpand	%ymm9, %ymm11, %ymm11
	vpxor	%ymm11, %ymm1, %ymm1	/* LO := LO ^ ((LO ^ MID1) & mask)  */

	vpxor	%ymm2, %ymm4, %ymm11	/* HI ^ MID                         */
	vpand	%ymm10, %ymm11, %ymm11
	vpxor	%ymm11, %ymm2, %ymm2	/* HI := HI ^ ((HI ^ MID) & mask)   */

	decl	%r11d
	jne	.Lvstep

	vmovdqu	%ymm1, (%r15)		/* store the four lower bounds      */
	addq	$32, %r14
	addq	$32, %r15
	decq	%rbx
	jne	.Lvgroup

	/* --- scalar tail: the last q & 3 keys --------------------------- */
.Ltail:
	movl	48(%rsp), %ebx
	testl	%ebx, %ebx
	je	.Ldone

	.p2align 4
.Ltailloop:
	movq	(%r14), %rax		/* key                              */
	xorl	%ecx, %ecx		/* lo = 0                           */
	movq	%r12, %rdi		/* hi = n                           */

	.p2align 4
.Ltailstep:
	cmpq	%rdi, %rcx		/* while (lo < hi)                  */
	jae	.Ltailstore
	movq	%rdi, %rsi
	subq	%rcx, %rsi
	shrq	$1, %rsi
	leaq	(%rcx,%rsi), %rsi	/* mid                              */
	movq	(%r13,%rsi,8), %rdx	/* sorted[mid]  (mid < hi <= n)     */
	leaq	1(%rsi), %r8
	cmpq	%rdx, %rax		/* key ? sorted[mid]                */
	cmovg	%r8, %rcx		/* key >  val : lo = mid + 1        */
	cmovle	%rsi, %rdi		/* key <= val : hi = mid            */
	jmp	.Ltailstep

.Ltailstore:
	movq	%rcx, (%r15)		/* answer                           */
	addq	$8, %r14
	addq	$8, %r15
	decl	%ebx
	jne	.Ltailloop

	/* --- epilogue --------------------------------------------------- */
.Ldone:
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
