	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

/* 
   void jacobi1d(long tsteps, long n, double *A, double *B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B
*/
jacobi1d:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	/* r8 = n - 1 (upper bound, exclusive) */
	leaq	-1(%rsi), %r8

	/* r9 = 1 (lower bound) */
	mov	$1, %r9

	/* aliases */
	mov	%rdx, %r10		/* r10 = A */
	mov	%rcx, %r11		/* r11 = B */

	/* t loop counter in r12 */
	xor	%r12, %r12
.Ltloop:
	cmp	%rdi, %r12
	jge	.Ldone

	/* ===== first pass: B[i] = (A[i-1]+A[i]+A[i+1])/3.0 ===== */
	mov	%r9, %rax		/* i = 1 */
.Lipass1:
	cmp	%r8, %rax
	jge	.Lendpass1

	/* offsets */
	leaq	-8(,%rax,8), %rcx	/* i-1 */
	leaq	(,%rax,8), %rdx		/* i */
	leaq	8(,%rax,8), %rsi	/* i+1 */

	movsd	(%r10,%rcx), %xmm0
	movsd	(%r10,%rdx), %xmm1
	movsd	(%r10,%rsi), %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	movsd	.LC0(%rip), %xmm1
	divsd	%xmm1, %xmm0
	movsd	%xmm0, (%r11,%rdx)

	inc	%rax
	jmp	.Lipass1
.Lendpass1:

	/* ===== second pass: A[i] = (B[i-1]+B[i]+B[i+1])/3.0 ===== */
	mov	%r9, %rax		/* i = 1 */
.Lipass2:
	cmp	%r8, %rax
	jge	.Lendpass2

	leaq	-8(,%rax,8), %rcx
	leaq	(,%rax,8), %rdx
	leaq	8(,%rax,8), %rsi

	movsd	(%r11,%rcx), %xmm0
	movsd	(%r11,%rdx), %xmm1
	movsd	(%r11,%rsi), %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	movsd	.LC0(%rip), %xmm1
	divsd	%xmm1, %xmm0
	movsd	%xmm0, (%r10,%rdx)

	inc	%rax
	jmp	.Lipass2
.Lendpass2:

	inc	%r12
	jmp	.Ltloop
.Ldone:

	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	jacobi1d, .-jacobi1d

	.section .rodata
.LC0:
	.double 3.0
