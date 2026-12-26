	.text
	.globl	heat3d
	.type	heat3d, @function

heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	movq	%rdi, %r13		// r13 = tsteps
	movq	%rsi, %r12		// r12 = n
	movq	%rdx, %r14		// r14 = A
	movq	%rcx, %r15		// r15 = B

	leaq	(,%rsi,8), %r11		// r11 = jStride
	movq	%rsi, %rax
	imulq	%rax, %rax
	leaq	(,%rax,8), %r10		// r10 = iStride

	leaq	-1(%rsi), %r8		// r8 = n-1

	testq	%r13, %r13
	jle	.Ldone

.Ltime_loop:
	// Phase 1: B = f(A)
	call	.Ldo_stencil
	movq	%r14, %rsi
	movq	%r15, %rdi
	// swap A and B for phase 2
	xchgq	%r14, %r15
	call	.Ldo_stencil
	xchgq	%r14, %r15

	decq	%r13
	jg	.Ltime_loop

.Ldone:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

// r14 = src, r15 = dst, r8 = n-1, r10 = iStride, r11 = jStride, r12 = n
// Computes: dst[interior] = 0.125*(sum_6_neighbors) + 0.25*center  wait no
// Actually: dst = 0.125*(n[i-1]+n[i+1]) + 0.125*(n[j-1]+n[j+1]) + 0.125*(n[k-1]+n[k+1])
//           + src[c]*(1 - 6*0.125)
//           = 0.125*sum_6 + src[c]*0.25

.Ldo_stencil:
	movq	$1, %rax		// i
.Ls_i:
	cmpq	%r8, %rax
	jge	.Ls_done
	movq	$1, %rbx		// j
.Ls_j:
	cmpq	%r8, %rbx
	jge	.Ls_next_i

	// offset = ((i*n + j)*n + 1)*8
	movq	%rax, %rcx
	imulq	%r12, %rcx
	addq	%rbx, %rcx
	imulq	%r12, %rcx
	addq	$1, %rcx		// k=1
	leaq	(,%rcx,8), %rcx		// byte offset
	leaq	(%r14,%rcx), %rdx	// rdx = &src[i][j][1]
	leaq	(%r15,%rcx), %rsi	// rsi = &dst[i][j][1]

	movq	$1, %rdi		// k

.Ls_k:
	cmpq	%r8, %rdi
	jge	.Ls_next_j

	// center = src[i][j][k] = (%rdx)
	// neighbors: 8(%rdx), -8(%rdx), (%rdx,%r11), -%r11(%rdx), (%rdx,%r10), -%r10(%rdx)

	vmovsd	(%rdx), %xmm0		// center

	vaddsd	8(%rdx), %xmm0, %xmm1	// + k+1
	vaddsd	-8(%rdx), %xmm1, %xmm1	// + k-1

	vaddsd	(%rdx,%r11), %xmm1, %xmm1	// + j+1
	movq	%r11, %rbp
	negq	%rbp
	vaddsd	(%rdx,%rbp), %xmm1, %xmm1	// + j-1

	vaddsd	(%rdx,%r10), %xmm1, %xmm1	// + i+1
	movq	%r10, %rbp
	negq	%rbp
	vaddsd	(%rdx,%rbp), %xmm1, %xmm1	// + i-1

	// xmm1 = sum of 6 neighbors + center
	// result = 0.125*(sum_6 - 6*center) + center
	//        = 0.125*sum_6 + 0.25*center
	//        = 0.125*(sum_6 + center) + 0.125*center
	//        = 0.125*(xmm1) + 0.125*center
	//        = 0.125*(xmm1 + center)
	// But xmm1 already has center added once, so xmm1 + center = sum_6 + 2*center
	// 0.125*(sum_6 + 2*center) = 0.125*sum_6 + 0.25*center ✓

	vaddsd	%xmm0, %xmm1, %xmm1	// xmm1 = sum_6 + 2*center
	vmulsd	.LC0125(%rip), %xmm1, %xmm1

	vmovsd	%xmm1, (%rsi)

	addq	$1, %rdi		// k++
	addq	$8, %rdx		// advance src pointer
	addq	$8, %rsi		// advance dst pointer
	jmp	.Ls_k

.Ls_next_j:
	addq	$1, %rbx
	jmp	.Ls_j

.Ls_next_i:
	addq	$1, %rax
	jmp	.Ls_i

.Ls_done:
	ret

	.section .rodata
	.align 8
.LC0125:
	.quad	0x3FC0000000000000	// 0.125
