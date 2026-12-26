/* LU factorisation with partial pivoting (row-major, AVX/AVX2)
 * long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A, rdx = ipiv
 */
	.section .rodata
	.align 16
absmask:
	.quad 0x7fffffffffffffff
	.quad 0x7fffffffffffffff

	.text
	.globl	lu
	.type	lu, @function
lu:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r8		/* n                 */
	mov	%rsi, %r9		/* A                 */
	mov	%rdx, %r10		/* ipiv               */
	xor	%eax, %eax		/* return value = 0   */
	test	%r8, %r8
	jle	.Ldone
	lea	0(,%r8,8), %r11		/* row stride (bytes) */
	vmovapd	absmask(%rip), %xmm5
	xor	%ecx, %ecx		/* k = 0              */

/* ---------------- main loop over k ---------------- */
.Lk:
	cmp	%r8, %rcx
	jge	.Ldone

	/* r12 = &A[k][k] */
	mov	%rcx, %r12
	imul	%r11, %r12
	add	%r9, %r12
	lea	(%r12,%rcx,8), %r12

	/* ---- pivot search: p = argmax_{i>=k} |A[i][k]| (smallest index) ---- */
	mov	%rcx, %r13		/* p = k              */
	mov	%r12, %rbp		/* &A[p][k]           */
	vmovsd	(%r12), %xmm0
	vandpd	%xmm5, %xmm0, %xmm0	/* maxv = |A[k][k]|   */
	mov	%rcx, %r14		/* i = k              */
	mov	%r12, %r15		/* &A[i][k]           */
.Lpiv:
	inc	%r14
	cmp	%r8, %r14
	jge	.Lpivdone
	add	%r11, %r15
	vmovsd	(%r15), %xmm1
	vandpd	%xmm5, %xmm1, %xmm1
	vucomisd %xmm0, %xmm1		/* |A[i][k]| vs maxv  */
	jbe	.Lpiv
	vmovapd	%xmm1, %xmm0
	mov	%r14, %r13
	mov	%r15, %rbp
	jmp	.Lpiv
.Lpivdone:
	mov	%r13, (%r10,%rcx,8)	/* ipiv[k] = p        */

	/* ---- singular pivot? ---- */
	vxorpd	%xmm3, %xmm3, %xmm3
	vmovsd	(%rbp), %xmm2
	vucomisd %xmm3, %xmm2
	jne	.Lnz
	jp	.Lnz			/* NaN -> not zero    */
	test	%rax, %rax
	jnz	.Lnext
	lea	1(%rcx), %rax		/* first zero pivot   */
	jmp	.Lnext

/* ---- row interchange k <-> p (full rows) ---- */
.Lnz:
	cmp	%rcx, %r13
	je	.Lnoswap
	mov	%rcx, %rdi
	imul	%r11, %rdi
	add	%r9, %rdi		/* &A[k][0]           */
	mov	%r13, %rsi
	imul	%r11, %rsi
	add	%r9, %rsi		/* &A[p][0]           */
	mov	%r8, %rbx
.Lswap:
	vmovsd	(%rdi), %xmm0
	vmovsd	(%rsi), %xmm1
	vmovsd	%xmm1, (%rdi)
	vmovsd	%xmm0, (%rsi)
	add	$8, %rdi
	add	$8, %rsi
	dec	%rbx
	jnz	.Lswap
.Lnoswap:

	/* ---- elimination ---- */
	vmovsd	(%r12), %xmm2		/* pivot = A[k][k]    */
	mov	%r8, %r14
	sub	%rcx, %r14
	dec	%r14			/* m = n-1-k          */
	test	%r14, %r14
	jle	.Lnext

	mov	%r12, %r15
	add	%r11, %r15		/* &A[k+1][k]         */
	lea	8(%r12), %rdi		/* &A[k][k+1]         */
	mov	%r14, %rbx		/* rows remaining     */
.Lrow:
	vmovsd	(%r15), %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0	/* l = A[i][k]/pivot  */
	vmovsd	%xmm0, (%r15)
	vbroadcastsd %xmm0, %ymm1

	lea	8(%r15), %rsi		/* &A[i][k+1]         */
	mov	%rdi, %rdx		/* &A[k][k+1]         */
	mov	%r14, %r13		/* j count            */
	cmp	$4, %r13
	jl	.Ltail
.Linner4:
	vmovupd	(%rdx), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vmovupd	(%rsi), %ymm4
	vsubpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi)
	add	$32, %rdx
	add	$32, %rsi
	sub	$4, %r13
	cmp	$4, %r13
	jge	.Linner4
.Ltail:
	test	%r13, %r13
	jz	.Linnerdone
.Ltail1:
	vmovsd	(%rdx), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	(%rsi), %xmm4
	vsubsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi)
	add	$8, %rdx
	add	$8, %rsi
	dec	%r13
	jnz	.Ltail1
.Linnerdone:
	add	%r11, %r15
	dec	%rbx
	jnz	.Lrow

.Lnext:
	inc	%rcx
	jmp	.Lk

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	lu, .-lu
