/* syrk: C = alpha * A * A^T + beta * C on lower triangle */
	.globl syrk
	.type syrk, @function

syrk:
	pushq	%rbx
	/* rbx = m & -4 */
	movq	%rsi, %rbx
	andq	$-4, %rbx

	/* r9 = &C[0][0] */
	movq	%rdx, %r9
	xorl	%edx, %edx		/* i = 0 */

.Lrow_i:
	cmpl	%edi, %edx
	jge	.Ldone

	/* r8 = &A[i][0] = A + i*m*8 */
	movq	%rcx, %r8
	movq	%rdx, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	addq	%rax, %r8

	xorl	%r11d, %r11d		/* j = 0 */
.Lcol_j:
	cmpl	%edx, %r11d
	jg	.Lnext_row

	/* r10 = &A[j][0] = A + j*m*8 */
	movq	%rcx, %r10
	movq	%r11, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	addq	%rax, %r10

	/* vector dot product */
	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax		/* k = 0 */
	cmpl	%ebx, %eax
	jge	.Ldot_scalar

.Ldot_vec:
	vmovupd	(%r8,%rax,8), %ymm3
	vmovupd	(%r10,%rax,8), %ymm4
	vfmadd231pd %ymm3, %ymm4, %ymm2
	addq	$4, %rax
	cmpl	%ebx, %eax
	jl	.Ldot_vec

	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm5
	jmp	.Ldot_tail

.Ldot_scalar:
	vxorpd	%xmm5, %xmm5, %xmm5

.Ldot_tail:
	cmpl	%esi, %eax
	jge	.Lupdate

.Lscalar_loop:
	vmovsd	(%r8,%rax,8), %xmm3
	vmovsd	(%r10,%rax,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5
	incq	%rax
	cmpl	%esi, %eax
	jl	.Lscalar_loop

.Lupdate:
	/* d in xmm5 */
	vmovsd	(%r9,%r11,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmulsd	%xmm0, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%r11,8)

	incq	%r11
	jmp	.Lcol_j

.Lnext_row:
	leaq	(,%rdi,8), %rax
	addq	%rax, %r9
	incl	%edx
	jmp	.Lrow_i

.Ldone:
	vzeroupper
	popq	%rbx
	ret
