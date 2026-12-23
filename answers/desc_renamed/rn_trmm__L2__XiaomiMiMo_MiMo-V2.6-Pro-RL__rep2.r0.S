/* x86-64 assembly (GNU assembler, AT&T syntax).

   void tri_left_apply(double *X, long cols, const double *L, double factor, long dim);

   Computes  X := factor * L^T * X,  where
     * L is unit lower triangular (column-major, dim x dim) with the
       strictly lower part L(r,c) for r > c used and everything else ignored,
     * X is dim x cols (column-major),
     * all inputs are produced in place in X.

   System V arguments:
     rdi  = X
     rsi  = cols
     rdx  = L
     xmm0 = factor
     rcx  = dim

   Algorithm
     1) X := factor * X            (one fast pass, linear in dim*cols)
     2) for each column k of X:
          for i = 0 .. dim-1:
            x[i] += dot( L(i+1:dim, i), x[i+1:dim] )

     Since L^T is unit upper triangular we have
        (L^T x)(i) = x(i) + sum_{j>i} L(j,i) * x(j),
     i.e. only rows strictly below row i of x are read while writing row i.
     Processing rows in increasing order therefore keeps this in place:
     when row i is produced, rows j > i still hold the original (pre-scaled)
     values.
*/

	.text
	.p2align 4
	.globl	tri_left_apply
	.type	tri_left_apply, @function
tri_left_apply:
	pushq	%r12

	/* ---------------------------------------------------------------
	   X := factor * X
	   --------------------------------------------------------------- */
	movq	%rcx, %rax
	imulq	%rsi, %rax			/* rax = dim * cols (elements) */

	vbroadcastsd	%xmm0, %ymm15		/* vector copy of factor */

	xorq	%r11, %r11			/* element index */
	movq	%rax, %r10
	shrq	$2, %r10			/* number of 4-element blocks */
	je	.scale_tail
.scale_vec_loop:
	vmovupd	(%rdi,%r11,8), %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi,%r11,8)
	addq	$4, %r11
	decq	%r10
	jnz	.scale_vec_loop
.scale_tail:
	cmpq	%rax, %r11
	jae	.scale_done
.scale_scalar_loop:
	vmovsd	(%rdi,%r11,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi,%r11,8)
	incq	%r11
	cmpq	%rax, %r11
	jb	.scale_scalar_loop
.scale_done:

	/* ---------------------------------------------------------------
	   X := L^T * X        (factor is already folded in)

	   Pointers:
	     rdi : column base of X (advanced by 8*dim each column)
	     rdx : base of L
	     r8  : 8*dim        (stride between columns of X)
	     r9  : 8*(dim+1)    (stride of a lower-triangular column of L)
	     r10 : xp = pointer to x[i+1]
	     r11 : lp = pointer to L(i+1,i)
	     rcx : n  = number of summation terms for row i
	   --------------------------------------------------------------- */

	movq	%rcx, %r8
	shlq	$3, %r8				/* r8 = 8*dim */
	leaq	8(%r8), %r9			/* r9 = 8*(dim+1) */

.cols_loop:
	testq	%rsi, %rsi
	je	.exit

	leaq	8(%rdi), %r10			/* xp = xptr + 8 */
	leaq	8(%rdx), %r11			/* lp = L + 8  (L(1,0)) */
	movq	%r8, %rcx
	shrq	$3, %rcx
	decq	%rcx				/* n = dim - 1 */

.rows_loop:
	testq	%rcx, %rcx
	je	.next_col

	/* scalar accumulator */
	vxorpd	%xmm7, %xmm7, %xmm7

	/* vector accumulators */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1

	movq	%rcx, %r12			/* remaining terms */
	xorq	%rax, %rax			/* element offset */

	/* main: 8 terms per iteration (two independent accumulators) */
	cmpq	$8, %r12
	jb	.dot_tail
.dot8_loop:
	vmovupd	(%r11,%rax,8), %ymm2
	vmovupd	32(%r11,%rax,8), %ymm3
	vmovupd	(%r10,%rax,8), %ymm4
	vmovupd	32(%r10,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm2, %ymm2
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$8, %rax
	subq	$8, %r12
	cmpq	$8, %r12
	jae	.dot8_loop

.dot_tail:
	/* 4-term vector chunk */
	cmpq	$4, %r12
	jb	.dot1
	vmovupd	(%r11,%rax,8), %ymm2
	vmovupd	(%r10,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %rax
	subq	$4, %r12

.dot1:
	/* remaining 0..3 terms */
	testq	%r12, %r12
	jz	.dot_done
	vmovsd	(%r11,%rax,8), %xmm2
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm7, %xmm7
	incq	%rax
	decq	%r12
	jnz	.dot1

.dot_done:
	/* horizontal sum of the vector accumulators */
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm7, %xmm0, %xmm0

	/* x[i] += sum */
	vaddsd	-8(%r10), %xmm0, %xmm0
	vmovsd	%xmm0, -8(%r10)

	/* next row: xp += 8, lp += 8*(dim+1), n -= 1 */
	addq	$8, %r10
	addq	%r9, %r11
	decq	%rcx
	jmp	.rows_loop

.next_col:
	addq	%r8, %rdi			/* xptr += 8*dim */
	decq	%rsi				/* one fewer column */
	jmp	.cols_loop

.exit:
	vzeroupper
	popq	%r12
	ret

	.size	tri_left_apply, .-tri_left_apply

	.section	.note.GNU-stack,"",@progbits
