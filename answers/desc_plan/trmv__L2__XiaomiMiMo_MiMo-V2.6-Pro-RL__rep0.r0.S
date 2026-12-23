/* ------------------------------------------------------------------
 * trmv:  y = L*x
 *
 *   n          : number of rows/columns (n >= 1)
 *   L          : n x n matrix, row-major; only j <= i is used
 *   x          : n doubles
 *   y          : n doubles (output)
 *
 *   y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * One dot product per row.  The inner loops walk the row of L and the
 * vector x with stride 1, so everything is a simple sequential scan.
 * AVX 256-bit packed doubles handle 4 columns at a time; the 0..3
 * leftover columns are done with scalar SSE.  Elements of the upper
 * triangle are never loaded, so their garbage contents are inert.
 *
 * System V AMD64:  rdi=n  rsi=L  rdx=x  rcx=y
 * Nothing is pushed, no call is made, no callee-saved register is used.
 * ------------------------------------------------------------------ */

	.file	"trmv.S"
	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	/* --- constants for the whole call ------------------------------ */
	movq	%rdi, %r10		/* r10 = n            */
	shlq	$3, %r10		/* r10 = 8*n, L row stride in bytes */
	movq	$1, %r9			/* r9 = len = i+1     (row i = r9-1) */

.Lrow:
	/* --- outer loop over the rows --------------------------------- */
	cmpq	%rdi, %r9		/* len <= n ?                       */
	jg	.Lexit			/* %r9 > n -> all rows done         */

	movq	%rsi, %rax		/* rax = scan pointer in the L row  */
	movq	%rdx, %r8		/* r8  = scan pointer in x          */
	vxorpd	%ymm0, %ymm0, %ymm0	/* vector accumulator               */
	vxorpd	%xmm3, %xmm3, %xmm3	/* scalar tail accumulator          */

	/* --- vector loop: full chunks of 4 columns --------------------- */
	movq	%r9, %r11
	shrq	$2, %r11		/* r11 = vecCount = len >> 2        */
	je	.Ltail			/* no full chunk -> scalar only     */
.Lvec:
	vmovups	(%rax), %ymm1		/* 4 doubles of L row               */
	vmovups	(%r8), %ymm2		/* 4 doubles of x                   */
	vmulpd	%ymm2, %ymm1, %ymm1	/* no FMA in the allowed ISA        */
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rax
	addq	$32, %r8
	decq	%r11
	jnz	.Lvec

	/* --- scalar tail: 0..3 leftover columns ------------------------ */
.Ltail:
	movq	%r9, %r11
	andq	$3, %r11		/* r11 = tail = len & 3             */
	je	.Lreduce		/* nothing left -> reduce           */
.Lscal:
	vmovsd	(%rax), %xmm4
	vmovsd	(%r8), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	addq	$8, %rax
	addq	$8, %r8
	decq	%r11
	jnz	.Lscal

	/* --- horizontal reduction and store ---------------------------- */
.Lreduce:
	vextractf128	$1, %ymm0, %xmm1	/* [p2 p3]                */
	vaddpd		%xmm1, %xmm0, %xmm0	/* [p0+p2, p1+p3]         */
	vpermilpd	$1, %xmm0, %xmm1	/* swap the two halves    */
	vaddsd		%xmm1, %xmm0, %xmm0	/* p0+p1+p2+p3            */
	vaddsd		%xmm3, %xmm0, %xmm0	/* plus the tail sum      */
	vmovsd		%xmm0, (%rcx)		/* y[i] = dot             */

	/* --- next row -------------------------------------------------- */
	addq	%r10, %rsi		/* rsi += 8*n  -> base of next row  */
	addq	$8, %rcx		/* y[i+1]                          */
	incq	%r9			/* len = i+2                       */
	jmp	.Lrow

.Lexit:
	vzeroupper			/* clean 256-bit state before ret   */
	ret

	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
