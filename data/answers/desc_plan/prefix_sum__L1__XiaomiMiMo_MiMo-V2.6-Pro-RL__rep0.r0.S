/* ------------------------------------------------------------------
   prefix_sum(long n, const long *a, long *out)
   System V AMD64: n -> %rdi, a -> %rsi, out -> %rdx, void return.
   AVX2 implementation: 4 elements (256 bits) per vector step,
   scalar tail for the remaining n & 3 elements.
   ------------------------------------------------------------------ */

	.file	"prefix_sum.S"
	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

prefix_sum:
	/* ---------- prologue ---------- */
	pushq	%rbx			/* callee-saved: holds the scalar running sum in the tail */

	testq	%rdi, %rdi
	jle	.Ldone			/* defensive: nothing to do for n <= 0 */

	/* ---------- setup ---------- */
	vpxor	%ymm2, %ymm2, %ymm2	/* zero register for the lane blend */
	vpxor	%ymm4, %ymm4, %ymm4	/* ymm4 = broadcast(s) with s = 0 */

	movq	%rdi, %rcx
	shrq	$2, %rcx		/* %rcx = chunk count = n >> 2 */
	andl	$3, %edi		/* %rdi = tail count  = n & 3   */

	testq	%rcx, %rcx
	jz	.Lvec_done		/* no full 4-element chunk */

	/* ---------- vector loop: 4 x int64 per iteration ----------
	   ymm0 = [a0, a1, a2, a3]                  (raw chunk)
	   ymm3 = up1 = [0, a0, a1, a2]
	   ymm1 = s1 = ymm0 + up1 = [a0, a0+a1, a1+a2, a2+a3]
	   ymm3 = up2 = [0, 0, s1[0], s1[1]]
	   ymm1 = p = s1 + up2 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
	   ymm1 = out = p + broadcast(old s)
	   ymm4 = broadcast(new s) = broadcast(lane 3 of ymm1)
	*/
	.p2align 4
.Lloop:
	vmovdqu	(%rsi), %ymm0			/* unaligned load of 4 longs */
	vpermq	$0x93, %ymm0, %ymm3		/* [a3, a0, a1, a2] */
	vpblendd $0x03, %ymm2, %ymm3, %ymm3	/* zero dwords 0..1 -> up1 = [0, a0, a1, a2] */
	vpaddq	%ymm3, %ymm0, %ymm1		/* s1 = [a0, a0+a1, a1+a2, a2+a3] */
	vperm2i128 $0x08, %ymm1, %ymm1, %ymm3	/* up2 = [0, 0, s1[0], s1[1]] */
	vpaddq	%ymm3, %ymm1, %ymm1		/* p  = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */
	vpaddq	%ymm4, %ymm1, %ymm1		/* add the running sum to every lane */
	vmovdqu	%ymm1, (%rdx)			/* store out[0..3] of this chunk */
	vpermq	$0xFF, %ymm1, %ymm4		/* broadcast lane 3 = new running sum */
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.Lloop

.Lvec_done:
	/* %rsi/%rdx already point at element 4*floor(n/4).
	   %ymm4 holds broadcast(s); 0 if the vector loop never ran. */
	vmovq	%xmm4, %rbx			/* s -> %rbx */

	testl	%edi, %edi
	jz	.Ldone				/* no remainder */

	/* ---------- scalar tail: remaining 1..3 elements ---------- */
.Ltail:
	addq	(%rsi), %rbx			/* s += a[i] */
	movq	%rbx, (%rdx)			/* out[i] = s */
	addq	$8, %rsi
	addq	$8, %rdx
	decl	%edi
	jnz	.Ltail

	/* ---------- epilogue ---------- */
.Ldone:
	vzeroupper
	popq	%rbx
	ret

	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
