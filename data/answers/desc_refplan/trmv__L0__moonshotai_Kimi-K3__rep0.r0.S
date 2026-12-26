/* trmv: lower-triangular matrix-vector multiply
 *
 *   void trmv(long n, const double *L, const double *x, double *y)
 *
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *   y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * Register use:
 *   rsi  = pointer to the current row of L, advanced by 8*n each row
 *   rax  = 8*n (row stride in bytes)
 *   r8   = i (row index), r9 = j (column index)
 *   r10  = i + 1 (number of used entries in the current row)
 *   r11  = r10 & -4 (count handled by the 4-wide vector loop)
 *   ymm0 = accumulator, ymm1 = temporary
 * Only caller-saved registers are used.
 */
	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	leaq	0(,%rdi,8), %rax	/* rax = 8*n = row stride in bytes */
	xorq	%r8, %r8		/* i = 0 */
	testq	%rdi, %rdi
	jle	.Ldone			/* nothing to do if n <= 0 */

.Lrow:
	leaq	1(%r8), %r10		/* r10 = i + 1 used entries this row */
	movq	%r10, %r11
	andq	$-4, %r11		/* r11 = vector part count (<= i+1) */

	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulator = 0 */
	xorq	%r9, %r9		/* j = 0 */

	cmpq	%r11, %r9		/* skip vector loop if fewer than 4 */
	jge	.Lreduce
.Lvec4:
	vmovupd	(%rsi,%r9,8), %ymm1	/* L[i][j..j+3] (only j <= i used) */
	vmulpd	(%rdx,%r9,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r9
	cmpq	%r11, %r9
	jl	.Lvec4

.Lreduce:				/* horizontal sum of ymm0 -> xmm0 */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	/* low double = sum of the 4 lanes */

.Ltail:					/* remaining columns j = r11 .. i */
	cmpq	%r8, %r9		/* while j <= i */
	jg	.Lstore
	vmovsd	(%rsi,%r9,8), %xmm1	/* L[i][j] */
	vmulsd	(%rdx,%r9,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r9
	jmp	.Ltail

.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)	/* y[i] = sum */
	addq	%rax, %rsi		/* advance to next row of L */
	incq	%r8
	cmpq	%rdi, %r8		/* while i < n */
	jl	.Lrow

.Ldone:
	vzeroupper
	ret
	.size	trmv, .-trmv
	.section .note.GNU-stack,"",@progbits
