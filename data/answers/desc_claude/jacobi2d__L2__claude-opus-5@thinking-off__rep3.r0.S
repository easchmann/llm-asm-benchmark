/* jacobi2d: 5-point Jacobi stencil, AVX implementation
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for t in [0,tsteps):
 *     B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
 *     A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
 *   for 1 <= i,j <= n-2 ; borders untouched.
 */

	.section .rodata
	.align	8
.LCpoint2:
	.quad	0x3FC999999999999A		/* 0.2 */

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

/* ---------------------------------------------------------------
 * SWEEP macro -- one full interior sweep src -> dst
 *
 *   in:    %rdi = src base pointer
 *          %rsi = dst base pointer
 *   held:  %rbp = n*8 (row stride in bytes)
 *          %rbx = n-2 (number of interior elements per row/col)
 *          %ymm15 = 0.2 broadcast
 *   clobbers: %rax %rcx %rdx %r8 %r9 %r10 %r11, %ymm0 %ymm1
 *
 * Pointer layout for row i (1 <= i <= n-2):
 *   %rax = &src[i][1]   center ;  -8(%rax)=left , 8(%rax)=right
 *   %rdx = %rax - rowbytes      up
 *   %r8  = %rax + rowbytes      down
 *   %rcx = &dst[i][1]           store target
 * src and dst are distinct arrays, so no intra-sweep aliasing.
 * --------------------------------------------------------------- */
.macro	SWEEP
	mov	%rbx, %r9			/* row countdown = n-2      */
	lea	8(%rdi,%rbp), %rax		/* &src[1][1]               */
	lea	8(%rsi,%rbp), %rcx		/* &dst[1][1]               */
1:
	mov	%rax, %rdx
	sub	%rbp, %rdx			/* up   = center - stride   */
	lea	(%rax,%rbp), %r8		/* down = center + stride   */
	xor	%r10d, %r10d			/* byte offset within row   */
	mov	%rbx, %r11			/* elements left in row     */

	cmp	$8, %r11
	jl	4f
3:						/* 8 doubles / iteration    */
	vmovupd	(%rax,%r10), %ymm0
	vmovupd	32(%rax,%r10), %ymm1
	vaddpd	-8(%rax,%r10), %ymm0, %ymm0
	vaddpd	24(%rax,%r10), %ymm1, %ymm1
	vaddpd	8(%rax,%r10), %ymm0, %ymm0
	vaddpd	40(%rax,%r10), %ymm1, %ymm1
	vaddpd	(%rdx,%r10), %ymm0, %ymm0
	vaddpd	32(%rdx,%r10), %ymm1, %ymm1
	vaddpd	(%r8,%r10), %ymm0, %ymm0
	vaddpd	32(%r8,%r10), %ymm1, %ymm1
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm0, (%rcx,%r10)
	vmovupd	%ymm1, 32(%rcx,%r10)
	add	$64, %r10
	sub	$8, %r11
	cmp	$8, %r11
	jge	3b
4:
	cmp	$4, %r11			/* 4-wide remainder         */
	jl	5f
	vmovupd	(%rax,%r10), %ymm0
	vaddpd	-8(%rax,%r10), %ymm0, %ymm0
	vaddpd	8(%rax,%r10), %ymm0, %ymm0
	vaddpd	(%rdx,%r10), %ymm0, %ymm0
	vaddpd	(%r8,%r10), %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%r10)
	add	$32, %r10
	sub	$4, %r11
5:
	test	%r11, %r11			/* scalar tail (0..3)       */
	jz	6f
7:
	vmovsd	(%rax,%r10), %xmm0
	vaddsd	-8(%rax,%r10), %xmm0, %xmm0
	vaddsd	8(%rax,%r10), %xmm0, %xmm0
	vaddsd	(%rdx,%r10), %xmm0, %xmm0
	vaddsd	(%r8,%r10), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%r10)
	add	$8, %r10
	dec	%r11
	jnz	7b
6:
	add	%rbp, %rax			/* advance one row          */
	add	%rbp, %rcx
	dec	%r9
	jnz	1b
.endm

/* --------------------------------------------------------------- */

jacobi2d:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	test	%rdi, %rdi			/* tsteps <= 0 ?            */
	jle	.Ldone

	mov	%rsi, %r14			/* n                        */
	lea	-2(%r14), %rbx			/* n-2 interior count       */
	test	%rbx, %rbx
	jle	.Ldone				/* nothing interior         */

	mov	%rdi, %r15			/* t countdown              */
	mov	%rdx, %r13			/* A                        */
	mov	%rcx, %r12			/* B                        */
	mov	%r14, %rbp
	shl	$3, %rbp			/* rowbytes = n*8           */

	vbroadcastsd	.LCpoint2(%rip), %ymm15

.Ltloop:
	mov	%r13, %rdi			/* src = A                  */
	mov	%r12, %rsi			/* dst = B                  */
	SWEEP

	mov	%r12, %rdi			/* src = B                  */
	mov	%r13, %rsi			/* dst = A                  */
	SWEEP

	dec	%r15
	jnz	.Ltloop

	vzeroupper
.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	jacobi2d, .-jacobi2d
	.section	.note.GNU-stack,"",@progbits
