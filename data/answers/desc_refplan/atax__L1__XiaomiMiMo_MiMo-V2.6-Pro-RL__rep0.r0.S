/*
 * atax(m, n, A, x, y, tmp)
 *   SysV AMD64: rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 *   y[0..n-1] = 0
 *   for i in 0..m-1:
 *       tmp[i] = sum_j A[i*n+j] * x[j]
 *       for j: y[j] += A[i*n+j] * tmp[i]
 *
 * AVX (256-bit) for the main code, scalar tails for n % 4 columns.
 * No calls, no stack usage, only caller-saved registers.
 */

	.text
	.p2align 4
	.globl	atax
	.type	atax,@function
atax:
	/* r11 = n rounded down to a multiple of 4 (end of the vector part) */
	mov	%rsi, %r11
	and	$-4, %r11

	/* ---------------------- clear y ---------------------- */
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%r10, %r10
	test	%r11, %r11
	je	.Ly_tail
.Ly_vec:
	vmovupd	%ymm0, (%r8,%r10,8)
	add	$4, %r10
	cmp	%r11, %r10
	jb	.Ly_vec
.Ly_tail:
	cmp	%rsi, %r10
	jae	.Ly_done
.Ly_rem:
	vmovsd	%xmm0, (%r8,%r10,8)
	inc	%r10
	cmp	%rsi, %r10
	jb	.Ly_rem
.Ly_done:

	/* ------------------- per-row loop -------------------- */
	test	%rdi, %rdi
	jle	.Ldone

.Lrow:
	/* --- s = sum_j A[i][j] * x[j] --- */
	vxorpd	%ymm1, %ymm1, %ymm1		/* 4-lane accumulator */
	xor	%r10, %r10
	test	%r11, %r11
	je	.Ldot_reduce
.Ldot_vec:
	vmovupd	(%rdx,%r10,8), %ymm2		/* A[i][j .. j+3]   */
	vmovupd	(%rcx,%r10,8), %ymm3		/* x[j .. j+3]      */
	vmulpd	%ymm3, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	add	$4, %r10
	cmp	%r11, %r10
	jb	.Ldot_vec

.Ldot_reduce:					/* add the 4 lanes together */
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1		/* scalar sum in xmm1[0] */

	cmp	%rsi, %r10
	jae	.Ldot_done
.Ldot_rem:
	vmovsd	(%rdx,%r10,8), %xmm2
	vmulsd	(%rcx,%r10,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	inc	%r10
	cmp	%rsi, %r10
	jb	.Ldot_rem
.Ldot_done:
	vmovsd	%xmm1, (%r9)			/* tmp[i] = s */

	/* --- y[j] += A[i][j] * s --- */
	vbroadcastsd	(%r9), %ymm1		/* s in all 4 lanes */
	xor	%r10, %r10
	test	%r11, %r11
	je	.Lupd_tail
.Lupd_vec:
	vmovupd	(%rdx,%r10,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r8,%r10,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%r10,8)
	add	$4, %r10
	cmp	%r11, %r10
	jb	.Lupd_vec
.Lupd_tail:
	cmp	%rsi, %r10
	jae	.Lupd_done
.Lupd_rem:
	vmovsd	(%rdx,%r10,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r8,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%r10,8)
	inc	%r10
	cmp	%rsi, %r10
	jb	.Lupd_rem
.Lupd_done:

	/* next row: A pointer += 8*n, tmp pointer += 8, rows left -- */
	lea	(%rdx,%rsi,8), %rdx
	add	$8, %r9
	dec	%rdi
	jg	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
