	.section .rodata
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0xffffffffffffffff

	.text
	.p2align 4
	.globl	lu
	.type	lu, @function
lu:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* r12 = n */
	movq	%rsi, %r13		/* r13 = A */
	movq	%rdx, %r14		/* r14 = ipiv */
	movq	%rdi, %r15
	shlq	$3, %r15		/* r15 = row stride in bytes */
	xorl	%ebx, %ebx		/* rbx = k */
	xorl	%ebp, %ebp		/* rbp = return value, initially zero */

.Lcolumn_loop:
	cmpq	%r12, %rbx
	jge	.Ldone

	/* r11 = address of row k. */
	movq	%rbx, %r11
	imulq	%r15, %r11
	addq	%r13, %r11

	/* Start the pivot search at row k. */
	vmovsd	(%r11,%rbx,8), %xmm0
	vandpd	.Labs_mask(%rip), %xmm0, %xmm0	/* current maximum */
	movq	%rbx, %rax		/* rax = pivot row p */
	leaq	1(%rbx), %rcx		/* rcx = candidate row i */
	movq	%r11, %rdx
	addq	%r15, %rdx		/* rdx = address of row i */

.Lpivot_loop:
	cmpq	%r12, %rcx
	jge	.Lpivot_found

	vmovsd	(%rdx,%rbx,8), %xmm1
	vandpd	.Labs_mask(%rip), %xmm1, %xmm1
	vcomisd	%xmm0, %xmm1
	jbe	.Lno_new_pivot		/* strictly greater: retain first on ties */
	vmovapd	%xmm1, %xmm0
	movq	%rcx, %rax

.Lno_new_pivot:
	addq	%r15, %rdx
	incq	%rcx
	jmp	.Lpivot_loop

.Lpivot_found:
	movq	%rax, (%r14,%rbx,8)	/* ipiv[k] = p */

	/* The absolute maximum is zero exactly when its bit pattern is zero. */
	movq	%xmm0, %rdx
	testq	%rdx, %rdx
	je	.Lsingular_column

	/* Swap rows k and p over their full length. */
	cmpq	%rbx, %rax
	je	.Lpivot_ready
	imulq	%r15, %rax
	addq	%r13, %rax		/* rax = address of row p */
	xorl	%ecx, %ecx

.Lswap_loop:
	cmpq	%r12, %rcx
	jge	.Lpivot_ready
	movq	(%r11,%rcx,8), %r8
	movq	(%rax,%rcx,8), %r9
	movq	%r9, (%r11,%rcx,8)
	movq	%r8, (%rax,%rcx,8)
	incq	%rcx
	jmp	.Lswap_loop

.Lpivot_ready:
	vmovsd	(%r11,%rbx,8), %xmm0	/* diagonal pivot */
	leaq	1(%rbx), %r8		/* r8 = i */
	movq	%r11, %r9
	addq	%r15, %r9		/* r9 = address of row i */

.Lrow_loop:
	cmpq	%r12, %r8
	jge	.Lnext_column

	/* Form and store L[i,k]. */
	vmovsd	(%r9,%rbx,8), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r9,%rbx,8)
	vbroadcastsd %xmm1, %ymm4

	leaq	1(%rbx), %rcx		/* j = k + 1 */

	/* Update four columns at a time. */
.Lupdate_vector_test:
	leaq	4(%rcx), %rdx
	cmpq	%r12, %rdx
	jg	.Lupdate_scalar

	vmovupd	(%r11,%rcx,8), %ymm2
	vmulpd	%ymm4, %ymm2, %ymm2
	vmovupd	(%r9,%rcx,8), %ymm3
	vsubpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r9,%rcx,8)
	addq	$4, %rcx
	jmp	.Lupdate_vector_test

.Lupdate_scalar:
	cmpq	%r12, %rcx
	jge	.Lrow_done
	vmovsd	(%r11,%rcx,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r9,%rcx,8), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%rcx,8)
	incq	%rcx
	jmp	.Lupdate_scalar

.Lrow_done:
	addq	%r15, %r9
	incq	%r8
	jmp	.Lrow_loop

.Lsingular_column:
	testq	%rbp, %rbp
	jne	.Lnext_column
	leaq	1(%rbx), %rbp		/* record only the first singular column */

.Lnext_column:
	incq	%rbx
	jmp	.Lcolumn_loop

.Ldone:
	movq	%rbp, %rax
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	lu, .-lu

	.section .note.GNU-stack,"",@progbits
