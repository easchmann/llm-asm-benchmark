/* trmv: y[i] = sum_{j<=i} L[i][j] * x[j]
 *
 * void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Row-major L, stride n*8 bytes.  Only the lower triangle (j <= i) is read,
 * so the per-row dot product length is i+1.  AVX (no FMA / no AVX-512).
 */

	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	test	%rdi, %rdi
	jle	.Ldone			/* n < 1 -> nothing to do */

	push	%rbx
	mov	%rdi, %rbx
	shl	$3, %rbx		/* rbx = row stride in bytes = 8*n */
	xor	%r8, %r8		/* r8  = i = 0                  */
	mov	%rsi, %r9		/* r9  = &L[i][0]               */

.Lrow:
	lea	1(%r8), %r10		/* r10 = m = i+1 (row length)   */
	vxorpd	%xmm1, %xmm1, %xmm1	/* acc0 (also clears ymm1 high) */
	vxorpd	%xmm4, %xmm4, %xmm4	/* acc1                         */
	xor	%rax, %rax		/* rax = j = 0                  */

	mov	%r10, %r11
	and	$-8, %r11		/* r11 = m & ~7                 */
	jz	.Lv4			/* fewer than 8 elements        */

	.p2align 4
.Lv8:
	vmovupd	(%r9,%rax,8), %ymm2
	vmulpd	(%rdx,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	32(%r9,%rax,8), %ymm3
	vmulpd	32(%rdx,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4
	add	$8, %rax
	cmp	%r11, %rax
	jb	.Lv8

.Lv4:
	vaddpd	%ymm4, %ymm1, %ymm1	/* fold the two accumulators    */
	mov	%r10, %r11
	and	$-4, %r11		/* r11 = m & ~3                 */
	cmp	%r11, %rax
	jae	.Lhsum
	vmovupd	(%r9,%rax,8), %ymm2	/* at most one 4-wide block     */
	vmulpd	(%rdx,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	add	$4, %rax

.Lhsum:
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

.Ltail:					/* remaining 0..3 elements      */
	cmp	%r10, %rax
	jae	.Lstore
	vmovsd	(%r9,%rax,8), %xmm2
	vmulsd	(%rdx,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	inc	%rax
	jmp	.Ltail

.Lstore:
	vmovsd	%xmm1, (%rcx,%r8,8)
	add	%rbx, %r9		/* next row                     */
	inc	%r8
	cmp	%rdi, %r8
	jb	.Lrow

	vzeroupper
	pop	%rbx
.Ldone:
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
