/* sort8: sort each consecutive group of 8 longs ascending, in place.
 *   void sort8(long n, long *a);   n = positive multiple of 8
 *   rdi = n, rsi = a
 *
 * Strategy: process 4 groups (32 longs) at a time.  Load the 4 groups,
 * transpose so that ymmK holds element K of each of the 4 groups, run a
 * depth-6 / 19-comparator Batcher odd-even-merge network with lane-wise
 * min/max, transpose back, store.  Tail groups use insertion sort.
 */

	.text

/* ------------------------------------------------------------------ *
 * compare-exchange of two vectors of 4 packed signed int64:
 *      a' = min(a,b)      b' = max(a,b)        (lane-wise)
 * clobbers %ymm8, %ymm9
 * (no AVX-512: 64-bit min/max emulated with vpcmpgtq + vblendvpd)
 * ------------------------------------------------------------------ */
	.macro	CMPX a, b
	vpcmpgtq	\a, \b, %ymm8		/* mask = (b >  a)        */
	vblendvpd	%ymm8, \b, \a, %ymm9	/* tmp  = mask ? b : a    */
	vblendvpd	%ymm8, \a, \b, \a	/* a    = mask ? a : b    */
	vmovapd		%ymm9, \b		/* b    = max             */
	.endm

/* ------------------------------------------------------------------ *
 * 4x4 transpose of 64-bit elements (matrix transpose => involution)
 *   inputs i0..i3, scratch t0..t3, outputs o0..o3  (all must be distinct
 *   between the i/t sets and between the t/o sets)
 * ------------------------------------------------------------------ */
	.macro	TR4 i0,i1,i2,i3, t0,t1,t2,t3, o0,o1,o2,o3
	vpunpcklqdq	\i1, \i0, \t0
	vpunpckhqdq	\i1, \i0, \t1
	vpunpcklqdq	\i3, \i2, \t2
	vpunpckhqdq	\i3, \i2, \t3
	vperm2i128	$0x20, \t2, \t0, \o0
	vperm2i128	$0x20, \t3, \t1, \o1
	vperm2i128	$0x31, \t2, \t0, \o2
	vperm2i128	$0x31, \t3, \t1, \o3
	.endm

	.p2align 4
	.globl	sort8
	.type	sort8, @function
sort8:
	mov	%rdi, %r9
	shr	$3, %r9			/* r9  = number of groups of 8   */
	mov	%r9, %r10
	and	$3, %r10		/* r10 = tail groups (0..3)      */
	shr	$2, %r9			/* r9  = blocks of 4 groups      */
	test	%r9, %r9
	je	.Ltail

	.p2align 4
.Lblock:
	/* ---- load the 4 low halves  (elements 0..3 of each group) ---- */
	vmovdqu	  0(%rsi), %ymm10		/* group 0, elems 0..3 */
	vmovdqu	 64(%rsi), %ymm11		/* group 1, elems 0..3 */
	vmovdqu	128(%rsi), %ymm12		/* group 2, elems 0..3 */
	vmovdqu	192(%rsi), %ymm13		/* group 3, elems 0..3 */
	TR4	%ymm10,%ymm11,%ymm12,%ymm13, %ymm14,%ymm15,%ymm8,%ymm9, \
		%ymm0,%ymm1,%ymm2,%ymm3

	/* ---- load the 4 high halves (elements 4..7 of each group) ---- */
	vmovdqu	 32(%rsi), %ymm10		/* group 0, elems 4..7 */
	vmovdqu	 96(%rsi), %ymm11		/* group 1, elems 4..7 */
	vmovdqu	160(%rsi), %ymm12		/* group 2, elems 4..7 */
	vmovdqu	224(%rsi), %ymm13		/* group 3, elems 4..7 */
	TR4	%ymm10,%ymm11,%ymm12,%ymm13, %ymm14,%ymm15,%ymm8,%ymm9, \
		%ymm4,%ymm5,%ymm6,%ymm7

	/* ymmK now holds element K of the 4 groups, one per 64-bit lane. */

	/* ---------- Batcher odd-even merge sort, n = 8 ---------- */
	/* layer 1 */
	CMPX	%ymm0, %ymm1
	CMPX	%ymm2, %ymm3
	CMPX	%ymm4, %ymm5
	CMPX	%ymm6, %ymm7
	/* layer 2 */
	CMPX	%ymm0, %ymm2
	CMPX	%ymm1, %ymm3
	CMPX	%ymm4, %ymm6
	CMPX	%ymm5, %ymm7
	/* layer 3 */
	CMPX	%ymm1, %ymm2
	CMPX	%ymm5, %ymm6
	/* layer 4 */
	CMPX	%ymm0, %ymm4
	CMPX	%ymm1, %ymm5
	CMPX	%ymm2, %ymm6
	CMPX	%ymm3, %ymm7
	/* layer 5 */
	CMPX	%ymm2, %ymm4
	CMPX	%ymm3, %ymm5
	/* layer 6 */
	CMPX	%ymm1, %ymm2
	CMPX	%ymm3, %ymm4
	CMPX	%ymm5, %ymm6
	/* -------------------------------------------------------- */

	/* ---- transpose back and store the low halves ---- */
	TR4	%ymm0,%ymm1,%ymm2,%ymm3, %ymm10,%ymm11,%ymm12,%ymm13, \
		%ymm14,%ymm15,%ymm8,%ymm9
	vmovdqu	%ymm14,   0(%rsi)
	vmovdqu	%ymm15,  64(%rsi)
	vmovdqu	%ymm8,  128(%rsi)
	vmovdqu	%ymm9,  192(%rsi)

	/* ---- transpose back and store the high halves ---- */
	TR4	%ymm4,%ymm5,%ymm6,%ymm7, %ymm10,%ymm11,%ymm12,%ymm13, \
		%ymm14,%ymm15,%ymm8,%ymm9
	vmovdqu	%ymm14,  32(%rsi)
	vmovdqu	%ymm15,  96(%rsi)
	vmovdqu	%ymm8,  160(%rsi)
	vmovdqu	%ymm9,  224(%rsi)

	add	$256, %rsi
	dec	%r9
	jne	.Lblock

/* ------------------- tail: 0..3 remaining groups ------------------- */
.Ltail:
	test	%r10, %r10
	je	.Ldone

	.p2align 4
.Lgroup:
	mov	$1, %rax			/* i = 1 */
.Lins_i:
	mov	(%rsi,%rax,8), %rdx		/* x = a[i] */
	mov	%rax, %r11			/* j = i    */
.Lins_j:
	mov	-8(%rsi,%r11,8), %r8		/* a[j-1]   */
	cmp	%rdx, %r8
	jle	.Lins_put
	mov	%r8, (%rsi,%r11,8)		/* a[j] = a[j-1] */
	dec	%r11
	jnz	.Lins_j
.Lins_put:
	mov	%rdx, (%rsi,%r11,8)		/* a[j] = x */
	inc	%rax
	cmp	$8, %rax
	jl	.Lins_i

	add	$64, %rsi
	dec	%r10
	jne	.Lgroup

.Ldone:
	vzeroupper
	ret

	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits
