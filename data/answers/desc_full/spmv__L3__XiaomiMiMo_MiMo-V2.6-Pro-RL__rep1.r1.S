/*
 *  spmv.S  --  y = A*x  for a sparse matrix in compressed sparse row (CSR) form
 *
 *  void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *            const double *val, const double *x, double *y);
 *
 *  y[i] = sum_{j = rowptr[i]}^{rowptr[i+1]-1}  val[j] * x[ col[j] ]
 *
 *  System V AMD64 ABI (arguments):
 *      %rdi = nrows          8(%rsp on entry) = y
 *      %rsi = ncols          (not needed for the computation)
 *      %rdx = rowptr
 *      %rcx = col
 *      %r8  = val
 *      %r9  = x
 *
 *  Register use inside the routine:
 *      %rbx  = y                     %rbp  = walking pointer into rowptr
 *      %r12  = base of col           %r13  = base of val
 *      %r14  = base of x             %r15  = rows still to do
 *      %r8/%r9 = cursors into col / val for the current row
 *      %rax,%rdi,%rsi,%rdx = scratch
 *      %xmm0..%xmm3 = four independent accumulators (hides add latency)
 */

	.file	"spmv.S"
	.text
	.globl	spmv
	.type	spmv, @function

	.p2align 4
spmv:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %rbx		/* y (rsp = entry rsp - 48)     */
	movq	%rdx, %rbp		/* rowptr cursor                */
	movq	%rcx, %r12		/* col  base                    */
	movq	%r8,  %r13		/* val  base                    */
	movq	%r9,  %r14		/* x    base                    */
	movq	%rdi, %r15		/* rows remaining               */

	testq	%r15, %r15
	jle	.Ldone

	.p2align 4
.Lrow:
	movq	(%rbp), %rax		/* jstart = rowptr[i]           */
	movq	8(%rbp), %rdi		/* jend   = rowptr[i+1]         */
	addq	$8, %rbp
	subq	%rax, %rdi		/* n = number of nonzeros       */

	xorps	%xmm0, %xmm0		/* zero the accumulators so     */
	xorps	%xmm1, %xmm1		/* empty rows yield 0           */
	xorps	%xmm2, %xmm2
	xorps	%xmm3, %xmm3

	testq	%rdi, %rdi
	jle	.Lstore

	leaq	(%r12,%rax,8), %r8	/* r8 = &col[jstart]            */
	leaq	(%r13,%rax,8), %r9	/* r9 = &val[jstart]            */

	movq	%rdi, %rdx
	andq	$3, %rdx		/* n mod 4 stragglers           */
	jz	.Lquad

	.p2align 4
.Ltail:
	movq	(%r8), %rsi		/* column index                 */
	movsd	(%r9), %xmm4		/* value                        */
	mulsd	(%r14,%rsi,8), %xmm4	/* value * x[col]               */
	addsd	%xmm4, %xmm0
	addq	$8, %r8
	addq	$8, %r9
	decq	%rdx
	jnz	.Ltail

.Lquad:
	shrq	$2, %rdi		/* number of groups of four     */
	jz	.Lstore

	.p2align 4
.Lgroup:				/* four nonzeros per round      */
	movq	(%r8), %rsi
	movsd	(%r9), %xmm4
	mulsd	(%r14,%rsi,8), %xmm4
	addsd	%xmm4, %xmm0

	movq	8(%r8), %rsi
	movsd	8(%r9), %xmm5
	mulsd	(%r14,%rsi,8), %xmm5
	addsd	%xmm5, %xmm1

	movq	16(%r8), %rsi
	movsd	16(%r9), %xmm6
	mulsd	(%r14,%rsi,8), %xmm6
	addsd	%xmm6, %xmm2

	movq	24(%r8), %rsi
	movsd	24(%r9), %xmm7
	mulsd	(%r14,%rsi,8), %xmm7
	addsd	%xmm7, %xmm3

	addq	$32, %r8
	addq	$32, %r9
	decq	%rdi
	jnz	.Lgroup

.Lstore:
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	movsd	%xmm0, (%rbx)		/* y[i] = sum                   */
	addq	$8, %rbx
	decq	%r15
	jnz	.Lrow

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	spmv, .-spmv
	.section	.note.GNU-stack,"",@progbits
