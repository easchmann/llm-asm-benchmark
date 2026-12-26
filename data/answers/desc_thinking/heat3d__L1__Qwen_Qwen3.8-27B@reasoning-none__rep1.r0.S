	.file	"heat3d.S"
	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	push	%rbp
	mov	%rsp, %rbp
	push	%r15
	push	%r14
	push	%r13
	push	%r12
	push	%r11
	push	%r10
	push	%r9
	push	%r8
	push	%rbx
	push	%rsi

	mov	%rdi, %r12
	mov	%rsi, %r13
	mov	%rdx, %r14
	mov	%rcx, %r15

	test	%r12, %r12
	jle	.Ldone

	mov	%r13, %rax
	imul	%r13, %rax
	mov	%rax, %r8		# plane_size

	mov	%r13, %r9
	dec	%r9			# n-1

.Louter:
	# Pass 1: src=A, dst=B
	mov	$1, %rcx
.Lp1_i:
	cmp	%r9, %rcx
	jge	.Lp1_done

	mov	%rcx, %rax
	imul	%r8, %rax
	lea	(%r14, %rax), %r10
	lea	(%r15, %rax), %r11

	mov	$1, %rdx
.Lp1_j:
	cmp	%r9, %rdx
	jge	.Lp1_j_done

	mov	%rdx, %rax
	imul	%r13, %rax
	lea	(%r10, %rax), %rbx
	lea	(%r11, %rax), %rsi

	mov	$1, %rax
.Lp1_k:
	cmp	%r9, %rax
	jge	.Lp1_k_done

	push	%r10
	push	%r11

	lea	(%rbx, %rax, 8), %r10
	movsd	(%r10), %xmm0
	movsd	(%r10, %r8), %xmm1
	movsd	(%r10, -%r8), %xmm2
	addsd	%xmm2, %xmm1
	movsd	(%r10, %r13), %xmm2
	movsd	(%r10, -%r13), %xmm3
	addsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1
	movsd	(%r10, 8), %xmm2
	movsd	(%r10, -8), %xmm3
	addsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1

	movsd	.LC2(%rip), %xmm2
	mulsd	%xmm0, %xmm2
	addsd	%xmm1, %xmm2
	movsd	.LC0125(%rip), %xmm3
	mulsd	%xmm3, %xmm2

	lea	(%rsi, %rax, 8), %r10
	movsd	%xmm2, (%r10)

	pop	%r11
	pop	%r10
	inc	%rax
	jmp	.Lp1_k

.Lp1_k_done:
	inc	%rdx
	jmp	.Lp1_j

.Lp1_j_done:
	inc	%rcx
	jmp	.Lp1_i

.Lp1_done:
	# Pass 2: src=B, dst=A
	mov	$1, %rcx
.Lp2_i:
	cmp	%r9, %rcx
	jge	.Lp2_done

	mov	%rcx, %rax
	imul	%r8, %rax
	lea	(%r15, %rax), %r10
	lea	(%r14, %rax), %r11

	mov	$1, %rdx
.Lp2_j:
	cmp	%r9, %rdx
	jge	.Lp2_j_done

	mov	%rdx, %rax
	imul	%r13, %rax
	lea	(%r10, %rax), %rbx
	lea	(%r11, %rax), %rsi

	mov	$1, %rax
.Lp2_k:
	cmp	%r9, %rax
	jge	.Lp2_k_done

	push	%r10
	push	%r11

	lea	(%rbx, %rax, 8), %r10
	movsd	(%r10), %xmm0
	movsd	(%r10, %r8), %xmm1
	movsd	(%r10, -%r8), %xmm2
	addsd	%xmm2, %xmm1
	movsd	(%r10, %r13), %xmm2
	movsd	(%r10, -%r13), %xmm3
	addsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1
	movsd	(%r10, 8), %xmm2
	movsd	(%r10, -8), %xmm3
	addsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1

	movsd	.LC2(%rip), %xmm2
	mulsd	%xmm0, %xmm2
	addsd	%xmm1, %xmm2
	movsd	.LC0125(%rip), %xmm3
	mulsd	%xmm3, %xmm2

	lea	(%rsi, %rax, 8), %r10
	movsd	%xmm2, (%r10)

	pop	%r11
	pop	%r10
	inc	%rax
	jmp	.Lp2_k

.Lp2_k_done:
	inc	%rdx
	jmp	.Lp2_j

.Lp2_j_done:
	inc	%rcx
	jmp	.Lp2_i

.Lp2_done:

	dec	%r12
	jg	.Louter

.Ldone:
	pop	%rsi
	pop	%rbx
	pop	%r8
	pop	%r9
	pop	%r10
	pop	%r11
	pop	%r12
	pop	%r13
	pop	%r14
	pop	%r15
	pop	%rbp
	ret

	.size	heat3d, .-heat3d
	.section	.rodata
	.align 8
.LC2:
	.quad	2.0
	.align 8
.LC0125:
	.quad	0.125
	.section	.note.GNU-stack,"",@progbits
