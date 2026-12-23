/* sort8(long n, long *a)
 *
 * System V AMD64:  rdi = n, rsi = a
 * For every group g of 8 consecutive longs a[8g..8g+7], sort that group
 * in place in ascending signed 64-bit order.  n is a positive multiple of 8.
 *
 * Per group: 2 x AVX2 256-bit loads, unpack to GPRs, a fixed 19-comparator
 * Batcher odd-even sorting network executed branch-free with cmp/cmov,
 * repack, 2 x AVX2 256-bit stores.  No calls, no data dependent branches.
 *
 * Register map inside the network (group elements):
 *   E0=%rax E1=%rcx E2=%rdx E3=%r8 E4=%r9 E5=%r10 E6=%r11 E7=%rdi
 *   scratch: %r12 (min/max temp), %xmm2/%xmm3/%xmm4 (lane temp)
 *   %rsi = running group base, %rbx = one-past-end byte address
 */

	.file	"sort8.s"
	.text
	.globl	sort8
	.type	sort8,@function

sort8:
	pushq	%rbx
	pushq	%r12

	/* end pointer = a + n*8 bytes */
	leaq	(%rsi,%rdi,8),%rbx

	/* ---------- main loop: one sorted group of 8 per iteration ---------- */
.Lgroup:
	leaq	64(%rsi),%rax		/* end of the current group */
	cmpq	%rbx,%rax
	ja	.Ltail			/* fewer than 8 elements remain */

	vmovdqu	(%rsi),%ymm0		/* a[0..3] */
	vmovdqu	32(%rsi),%ymm1		/* a[4..7] */

	/* unpack the 8 qwords into GPRs */
	vmovq	%xmm0,%rax		/* E0 = a[0] */
	vpsrldq	$8,%xmm0,%xmm2
	vmovq	%xmm2,%rcx		/* E1 = a[1] */
	vextracti128 $1,%ymm0,%xmm3
	vmovq	%xmm3,%rdx		/* E2 = a[2] */
	vpsrldq	$8,%xmm3,%xmm2
	vmovq	%xmm2,%r8		/* E3 = a[3] */

	vmovq	%xmm1,%r9		/* E4 = a[4] */
	vpsrldq	$8,%xmm1,%xmm2
	vmovq	%xmm2,%r10		/* E5 = a[5] */
	vextracti128 $1,%ymm1,%xmm3
	vmovq	%xmm3,%r11		/* E6 = a[6] */
	vpsrldq	$8,%xmm3,%xmm2
	vmovq	%xmm2,%rdi		/* E7 = a[7] */

	/* ===== 19 compare-exchanges (Batcher odd-even merge, network for 8)
	 * CX(i,j) := "ensure Ei <= Ej", i.e. min into Ei, max into Ej :
	 *     cmpq %Ej,%Ei / movq %Ei,%r12 / cmovge %Ej,%Ei / cmovge %r12,%Ej
	 */

	/* --- sort left half E0..E3 --- */
	cmpq	%rcx,%rax		/* CX(0,1) */
	movq	%rax,%r12
	cmovge	%rcx,%rax
	cmovge	%r12,%rcx

	cmpq	%r8,%rdx		/* CX(2,3) */
	movq	%rdx,%r12
	cmovge	%r8,%rdx
	cmovge	%r12,%r8

	cmpq	%rdx,%rax		/* CX(0,2) */
	movq	%rax,%r12
	cmovge	%rdx,%rax
	cmovge	%r12,%rdx

	cmpq	%r8,%rcx		/* CX(1,3) */
	movq	%rcx,%r12
	cmovge	%r8,%rcx
	cmovge	%r12,%r8

	cmpq	%rdx,%rcx		/* CX(1,2) */
	movq	%rcx,%r12
	cmovge	%rdx,%rcx
	cmovge	%r12,%rdx

	/* --- sort right half E4..E7 --- */
	cmpq	%r10,%r9		/* CX(4,5) */
	movq	%r9,%r12
	cmovge	%r10,%r9
	cmovge	%r12,%r10

	cmpq	%rdi,%r11		/* CX(6,7) */
	movq	%r11,%r12
	cmovge	%rdi,%r11
	cmovge	%r12,%rdi

	cmpq	%r11,%r9		/* CX(4,6) */
	movq	%r9,%r12
	cmovge	%r11,%r9
	cmovge	%r12,%r11

	cmpq	%rdi,%r10		/* CX(5,7) */
	movq	%r10,%r12
	cmovge	%rdi,%r10
	cmovge	%r12,%rdi

	cmpq	%r11,%r10		/* CX(5,6) */
	movq	%r10,%r12
	cmovge	%r11,%r10
	cmovge	%r12,%r11

	/* --- merge odds E0,E2,E4,E6 --- */
	cmpq	%r9,%rax		/* CX(0,4) */
	movq	%rax,%r12
	cmovge	%r9,%rax
	cmovge	%r12,%r9

	cmpq	%r11,%rdx		/* CX(2,6) */
	movq	%rdx,%r12
	cmovge	%r11,%rdx
	cmovge	%r12,%r11

	cmpq	%r9,%rdx		/* CX(2,4) */
	movq	%rdx,%r12
	cmovge	%r9,%rdx
	cmovge	%r12,%r9

	/* --- merge evens E1,E3,E5,E7 --- */
	cmpq	%r10,%rcx		/* CX(1,5) */
	movq	%rcx,%r12
	cmovge	%r10,%rcx
	cmovge	%r12,%r10

	cmpq	%rdi,%r8		/* CX(3,7) */
	movq	%r8,%r12
	cmovge	%rdi,%r8
	cmovge	%r12,%rdi

	cmpq	%r10,%r8		/* CX(3,5) */
	movq	%r8,%r12
	cmovge	%r10,%r8
	cmovge	%r12,%r10

	/* --- final bubble --- */
	cmpq	%rdx,%rcx		/* CX(1,2) */
	movq	%rcx,%r12
	cmovge	%rdx,%rcx
	cmovge	%r12,%rdx

	cmpq	%r9,%r8		/* CX(3,4) */
	movq	%r8,%r12
	cmovge	%r9,%r8
	cmovge	%r12,%r9

	cmpq	%r11,%r10		/* CX(5,6) */
	movq	%r10,%r12
	cmovge	%r11,%r10
	cmovge	%r12,%r11

	/* repack the sorted group into two ymm registers */
	vmovq	%rax,%xmm0
	vmovq	%rcx,%xmm2
	vpunpcklqdq %xmm2,%xmm0,%xmm0	/* [E0,E1] */
	vmovq	%rdx,%xmm3
	vmovq	%r8,%xmm4
	vpunpcklqdq %xmm4,%xmm3,%xmm3	/* [E2,E3] */
	vinserti128 $1,%xmm3,%ymm0,%ymm0

	vmovq	%r9,%xmm1
	vmovq	%r10,%xmm2
	vpunpcklqdq %xmm2,%xmm1,%xmm1	/* [E4,E5] */
	vmovq	%r11,%xmm3
	vmovq	%rdi,%xmm4
	vpunpcklqdq %xmm4,%xmm3,%xmm3	/* [E6,E7] */
	vinserti128 $1,%xmm3,%ymm1,%ymm1

	vmovdqu	%ymm0,(%rsi)
	vmovdqu	%ymm1,32(%rsi)

	addq	$64,%rsi		/* next group */
	jmp	.Lgroup

	/* Defensive tail (unreachable for contractual n): sort the remaining
	 * fewer-than-8 elements in place with an insertion pass that never
	 * touches memory outside [rsi,rbx).
	 */
.Ltail:
	cmpq	%rbx,%rsi
	jae	.Ldone
	leaq	8(%rsi),%rax		/* i = 1 */
.Lins:
	cmpq	%rbx,%rax
	jae	.Ldone
	movq	(%rax),%rcx		/* key = a[i] */
	movq	%rax,%rdx		/* scan = i */
.Lins_shift:
	cmpq	%rsi,%rdx
	jbe	.Lins_place
	movq	-8(%rdx),%r8		/* prev = a[scan-1] */
	cmpq	%r8,%rcx
	jge	.Lins_place		/* key >= prev  -> position found */
	movq	%r8,(%rdx)		/* a[scan] = prev */
	subq	$8,%rdx		/* scan-- */
	jmp	.Lins_shift
.Lins_place:
	movq	%rcx,(%rdx)
	addq	$8,%rax
	jmp	.Lins

.Ldone:
	vzeroupper
	popq	%r12
	popq	%rbx
	ret

	.size	sort8,.-sort8
	.section	.note.GNU-stack,"",@progbits
