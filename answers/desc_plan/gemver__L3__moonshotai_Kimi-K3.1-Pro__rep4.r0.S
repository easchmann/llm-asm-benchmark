	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Preserve n, A, x, w, y, alpha, and beta.
	movq	%rdi, %rbx
	movq	%rsi, %r12
	movq	24(%rbp), %r13
	movq	16(%rbp), %r14
	movq	32(%rbp), %r15
	vmovapd	%xmm0, %xmm14
	vmovapd	%xmm1, %xmm15

	# r11 = row stride in bytes, r10 = n rounded down to a multiple of 4.
	movq	%rbx, %r11
	shlq	$3, %r11
	movq	%rbx, %r10
	andq	$-4, %r10

	# Phase 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j].
	movq	%r12, %rsi
	xorl	%edi, %edi
.Lphase1_row:
	cmpq	%rbx, %rdi
	jae	.Lphase1_done

	vbroadcastsd	(%rdx,%rdi,8), %ymm4
	vbroadcastsd	(%r8,%rdi,8), %ymm5
	xorl	%eax, %eax

.Lphase1_vector:
	cmpq	%r10, %rax
	jae	.Lphase1_tail

	vmovupd	(%rsi,%rax,8), %ymm0
	vmovupd	(%rcx,%rax,8), %ymm1
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	(%r9,%rax,8), %ymm1
	vmulpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi,%rax,8)

	addq	$4, %rax
	jmp	.Lphase1_vector

.Lphase1_tail:
	cmpq	%rbx, %rax
	jae	.Lphase1_next_row

	vmovsd	(%rsi,%rax,8), %xmm0
	vmovsd	(%rcx,%rax,8), %xmm1
	vmulsd	%xmm4, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%r9,%rax,8), %xmm1
	vmulsd	%xmm5, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rax,8)

	incq	%rax
	jmp	.Lphase1_tail

.Lphase1_next_row:
	addq	%r11, %rsi
	incq	%rdi
	jmp	.Lphase1_row

.Lphase1_done:
	# Phase 2, first part: x[i] += z[i].
	movq	40(%rbp), %rdx
	xorl	%eax, %eax

.Lphase2_z_vector:
	cmpq	%r10, %rax
	jae	.Lphase2_z_tail

	vmovupd	(%r13,%rax,8), %ymm0
	vmovupd	(%rdx,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%rax,8)

	addq	$4, %rax
	jmp	.Lphase2_z_vector

.Lphase2_z_tail:
	cmpq	%rbx, %rax
	jae	.Lphase2_z_done

	vmovsd	(%r13,%rax,8), %xmm0
	vmovsd	(%rdx,%rax,8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%rax,8)

	incq	%rax
	jmp	.Lphase2_z_tail

.Lphase2_z_done:
	# Phase 2, second part:
	# x[i] += beta * sum_j A[j,i] * y[j].
	# Traverse A by rows so that its accesses remain contiguous.
	movq	%r12, %rsi
	xorl	%edi, %edi

.Lphase2_row:
	cmpq	%rbx, %rdi
	jae	.Lphase2_done

	# xmm0 = beta*y[j]; ymm1 contains that value in all four lanes.
	vmovsd	(%r15,%rdi,8), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovddup	%xmm0, %xmm1
	vinsertf128	$1, %xmm1, %ymm1, %ymm1

	xorl	%eax, %eax

.Lphase2_vector:
	cmpq	%r10, %rax
	jae	.Lphase2_tail

	vmovupd	(%rsi,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%r13,%rax,8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r13,%rax,8)

	addq	$4, %rax
	jmp	.Lphase2_vector

.Lphase2_tail:
	cmpq	%rbx, %rax
	jae	.Lphase2_next_row

	vmovsd	(%rsi,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%r13,%rax,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r13,%rax,8)

	incq	%rax
	jmp	.Lphase2_tail

.Lphase2_next_row:
	addq	%r11, %rsi
	incq	%rdi
	jmp	.Lphase2_row

.Lphase2_done:
	# Phase 3: w[i] += alpha * sum_j A[i,j] * x[j].
	movq	%r12, %rsi
	xorl	%edi, %edi

.Lphase3_row:
	cmpq	%rbx, %rdi
	jae	.Lgemver_done

	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax

.Lphase3_vector:
	cmpq	%r10, %rax
	jae	.Lphase3_reduce

	vmovupd	(%rsi,%rax,8), %ymm1
	vmulpd	(%r13,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rax
	jmp	.Lphase3_vector

.Lphase3_reduce:
	# Reduce the four vector lanes to one scalar partial dot product.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lphase3_tail:
	cmpq	%rbx, %rax
	jae	.Lphase3_finish_row

	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	(%r13,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rax
	jmp	.Lphase3_tail

.Lphase3_finish_row:
	vmulsd	%xmm14, %xmm0, %xmm0
	vmovsd	(%r14,%rdi,8), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r14,%rdi,8)

	addq	%r11, %rsi
	incq	%rdi
	jmp	.Lphase3_row

.Lgemver_done:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
