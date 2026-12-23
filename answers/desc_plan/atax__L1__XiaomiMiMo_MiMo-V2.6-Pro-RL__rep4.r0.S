/* atax — ATAX kernel in x86-64 assembly (GNU as, AT&T syntax, SysV AMD64, Linux).

   void atax(long m, long n, const double *A, const double *x, double *y, double *tmp);

     %rdi = m   (>= 1)    %rsi = n   (>= 1)
     %rdx = A             %rcx  = x
     %r8  = y             %r9   = tmp

   Computes
       y[j] = 0                                         for all j
       for i = 0 .. m-1:
           tmp[i] = sum_j A[i][j] * x[j]
           for j = 0 .. n-1: y[j] += A[i][j] * tmp[i]

   A is m x n, row-major (element (i,j) = A[i*n + j]).

   Implementation notes:
     - AVX (256-bit) vectorisation, 4 doubles per ymm; unaligned loads/stores
       everywhere (the caller's pointers need only be 8-byte aligned).
     - Every inner loop is split into a vector part over floor(count/4) chunks
       and a scalar tail over the remaining count%4 elements, so no element is
       touched twice and nothing past the end of an array is ever read/written.
     - No FMA is used: each product is rounded exactly as in C double arithmetic.
       The n addends of the row dot product are summed in four vertical groups
       (classical vectorisation); the final result is the mathematical sum of the
       same products, differing from a strictly in-order scalar sum only by
       rounding (a few ulps at most).
     - No callee-saved registers are used and no stack is touched, therefore there
       is no prologue/epilogue saving anything: only vzeroupper + ret.
*/
	.text
	.globl	atax
	.type	atax, @function
atax:
	vxorpd	%ymm0, %ymm0, %ymm0		/* all-zero vector */

	/* ---------------- Phase 0: zero y[0 .. n-1] ---------------- */
	movq	%r8, %rax			/* walking pointer into y */
	movq	%rsi, %r11
	shrq	$2, %r11			/* n/4 vector chunks */
	jz	.Lzero_scalar
.Lzero_vec:
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	decq	%r11
	jnz	.Lzero_vec
.Lzero_scalar:
	movq	%rsi, %r11
	andq	$3, %r11			/* n%4 scalar elements */
	jz	.Lzero_done
.Lzero_s_loop:
	vmovsd	%xmm0, (%rax)			/* store 0.0 */
	addq	$8, %rax
	decq	%r11
	jnz	.Lzero_s_loop
.Lzero_done:

	testq	%rdi, %rdi			/* m >= 1, guard is harmless */
	jz	.Ldone

	/* ---------------- Phase 1: row loop i = 0 .. m-1 ----------------
	   %rdi = rows left, %rsi = n, %rdx = &A[i][0],
	   %rcx = x, %r8 = y, %r9 = &tmp[i]                               */
.Lrow_loop:
	/* ---------- 1a: tmp[i] = sum_j A[i][j] * x[j] ---------- */
	movq	%rdx, %rax			/* pointer into current row */
	movq	%rcx, %r10			/* pointer into x */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rsi, %r11
	shrq	$4, %r11			/* n/16 unrolled vector steps */
	jz	.Ldot_vec
.Ldot_unroll:					/* 16 doubles per iteration */
	vmovupd	(%rax), %ymm4
	vmovupd	(%r10), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rax), %ymm4
	vmovupd	32(%r10), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%rax), %ymm4
	vmovupd	64(%r10), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%rax), %ymm4
	vmovupd	96(%r10), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$128, %rax
	addq	$128, %r10
	decq	%r11
	jnz	.Ldot_unroll
.Ldot_vec:
	movq	%rsi, %r11
	andq	$15, %r11			/* (n mod 16) ... */
	shrq	$2, %r11			/* ... / 4 vector steps */
	jz	.Ldot_tail
.Ldot_vec_loop:					/* 4 doubles per iteration */
	vmovupd	(%rax), %ymm4
	vmovupd	(%r10), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rax
	addq	$32, %r10
	decq	%r11
	jnz	.Ldot_vec_loop
.Ldot_tail:
	vxorpd	%xmm6, %xmm6, %xmm6		/* scalar tail accumulator */
	movq	%rsi, %r11
	andq	$3, %r11			/* n mod 4 */
	jz	.Ldot_reduce
.Ldot_tail_loop:
	vmovsd	(%rax), %xmm4
	vmulsd	(%r10), %xmm4, %xmm4		/* A[i][j] * x[j] */
	vaddsd	%xmm4, %xmm6, %xmm6
	addq	$8, %rax
	addq	$8, %r10
	decq	%r11
	jnz	.Ldot_tail_loop

.Ldot_reduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0		/* 4 lane sums */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0		/* full scalar vector sum */
	vaddsd	%xmm6, %xmm0, %xmm0		/* plus scalar tail */
	vmovsd	%xmm0, (%r9)			/* tmp[i] = result */

	/* ---------- 1b: y[j] += A[i][j] * tmp[i] ---------- */
	vmovsd	(%r9), %xmm4			/* scalar tmp[i] for the tail */
	vbroadcastsd	(%r9), %ymm2		/* 4-lane broadcast of tmp[i] */
	movq	%rdx, %rax			/* walk the row again */
	movq	%r8, %r10			/* walk y */
	movq	%rsi, %r11
	shrq	$2, %r11			/* n/4 vector steps */
	jz	.Lupd_tail
.Lupd_vec_loop:					/* 4 doubles per iteration */
	vmovupd	(%rax), %ymm0
	vmovupd	(%r10), %ymm1
	vmulpd	%ymm2, %ymm0, %ymm0		/* A[i][j..j+3] * tmp[i] */
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r10)
	addq	$32, %rax
	addq	$32, %r10
	decq	%r11
	jnz	.Lupd_vec_loop
.Lupd_tail:
	movq	%rsi, %r11
	andq	$3, %r11			/* n mod 4 */
	jz	.Lrow_next
.Lupd_tail_loop:
	vmovsd	(%rax), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0		/* A[i][j] * tmp[i] */
	vaddsd	(%r10), %xmm0, %xmm0		/* + y[j] */
	vmovsd	%xmm0, (%r10)
	addq	$8, %rax
	addq	$8, %r10
	decq	%r11
	jnz	.Lupd_tail_loop

	/* ---------- 1c: advance to the next row ---------- */
.Lrow_next:
	addq	$8, %r9				/* &tmp[i+1] */
	leaq	(%rdx,%rsi,8), %rdx		/* A_row += 8*n bytes */
	decq	%rdi
	jnz	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
