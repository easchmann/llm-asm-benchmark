	.file   "spmv.S"

	/*  void spmv(long nrows, long ncols, const long *rowptr,
	            const long *col, const double *val,
	            const double *x, double *y)

	    SysV x86-64 (System V AMD64) arguments:
	      %rdi   nrows          %rsi   ncols
	      %rdx   rowptr         %rcx   col
	      %r8    val            %r9    x
	      16(%rbp) y   (7th arg is on the stack, at 16(%rbp) after the
	                     prologue: push %rbp; movq %rsp,%rbp)

	    The dot product of every row is accumulated strictly left to
	    right, i.e.   s = ((v0*x[c0] + v1*x[c1]) + v2*x[c2]) + ... ,
	    exactly as the reference loop in the specification (separate
	    multiply and add, no reassociation).
	*/

	.text
	.globl  spmv
	.type   spmv, @function
	.p2align 4
spmv:
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    16(%rbp), %r10          /* y (walking output pointer) */
	movq    %rdx, %r12              /* rowptr (walking)           */
	movq    %rcx, %r13              /* col  base                  */
	movq    %r8,  %r14              /* val  base                  */
	movq    %r9,  %r15              /* x    base                  */
	/* %rdi = number of rows left to process (declared >= 1) */

	.p2align 4
.Lrow:
	movq    (%r12), %rax            /* k0 = rowptr[i]             */
	movq    8(%r12), %rsi           /* k1 = rowptr[i+1]           */
	addq    $16, %r12
	xorpd   %xmm0, %xmm0            /* sum = 0.0                  */
	subq    %rax, %rsi              /* n = k1 - k0  (>= 0)        */
	je      .Lstore                 /* empty row -> store 0.0     */
	leaq    (%r13,%rax,8), %rbx     /* col walk ptr               */
	leaq    (%r14,%rax,8), %rcx     /* val walk ptr               */
	cmpq    $4, %rsi
	jb      .Ltail

	.p2align 4
.Lloop4:
	/* Software prefetch, only used when enough elements are left so
	   that all touched addresses lie inside the current row data.   */
	cmpq    $64, %rsi
	jb      .Lnopfx
	prefetcht0 384(%rbx)            /* col stream, 48 elems ahead   */
	prefetcht0 384(%rcx)            /* val stream, 48 elems ahead   */
	movq    384(%rbx), %rdx         /* col[k+48] (in bounds)        */
	prefetcht0 (%r15,%rdx,8)        /* x[col[k+48]]                 */
.Lnopfx:

	movq    (%rbx), %rax
	movsd   (%rcx), %xmm1
	mulsd   (%r15,%rax,8), %xmm1
	addsd   %xmm1, %xmm0

	movq    8(%rbx), %rax
	movsd   8(%rcx), %xmm2
	mulsd   (%r15,%rax,8), %xmm2
	addsd   %xmm2, %xmm0

	movq    16(%rbx), %rax
	movsd   16(%rcx), %xmm3
	mulsd   (%r15,%rax,8), %xmm3
	addsd   %xmm3, %xmm0

	movq    24(%rbx), %rax
	movsd   24(%rcx), %xmm4
	mulsd   (%r15,%rax,8), %xmm4
	addsd   %xmm4, %xmm0

	addq    $32, %rbx
	addq    $32, %rcx
	subq    $4, %rsi
	cmpq    $4, %rsi
	jae     .Lloop4

.Ltail:
	testq   %rsi, %rsi
	je      .Lstore
.Lloop1:
	movq    (%rbx), %rax
	movsd   (%rcx), %xmm5
	mulsd   (%r15,%rax,8), %xmm5
	addsd   %xmm5, %xmm0
	addq    $8, %rbx
	addq    $8, %rcx
	decq    %rsi
	jne     .Lloop1

.Lstore:
	movsd   %xmm0, (%r10)           /* y[i] = sum                 */
	addq    $8, %r10
	decq    %rdi
	jne     .Lrow

	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret
	.size   spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
