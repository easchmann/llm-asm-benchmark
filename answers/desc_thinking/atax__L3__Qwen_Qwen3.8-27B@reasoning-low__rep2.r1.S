	.file	"atax.s"
	.text
	.globl atax
	.type atax, @function

atax:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Args: m=%rdi, n=%rsi, A=%rdx, x=%rcx, y=%r8, tmp=%r9
	movq	%rdi, %r12		# m
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A base
	movq	%rcx, %r15		# x base
	movq	%r9,  %rbx		# tmp base
	# %r8 = y base

	# ========== Phase 1: tmp = A * x ==========
	# tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]

	movq	%r14, %rax		# rax = row pointer
	movq	%rbx, %rdx		# rdx = tmp write pointer
	movq	%r12, %r11		# r11 = row counter (m)

.Lp1_row:
	testq	%r11, %r11
	je	.Lp1_done

	vpxorq	%ymm0, %ymm0, %ymm0
	vxorps	%xmm3, %xmm3, %xmm3
	movq	%r13, %rdi
	movq	%rax, %rsi
	movq	%r15, %rcx

.Lp1_vec:
	cmpl	$4, %edi
	jb	.Lp1_tail
	vmovupd	(%rsi), %ymm1
	vmovupd	(%rcx), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rsi
	addq	$32, %rcx
	subq	$4, %rdi
	jmp	.Lp1_vec

.Lp1_tail:
	testq	%rdi, %rdi
	je	.Lp1_hsum
.Lp1_tail_loop:
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rcx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3
	addq	$8, %rsi
	addq	$8, %rcx
	decq	%rdi
	jmp	.Lp1_tail_loop

.Lp1_hsum:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vshufpd	$0x55, %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0

	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdx
	leaq	(%rax, %r13, 8), %rax
	decq	%r11
	jmp	.Lp1_row

.Lp1_done:

	# ========== Phase 2: y = A^T * tmp ==========
	# y[j] = sum_{i=0}^{m-1} A[i*n+j] * tmp[i]

	movq	%r8, %rax
	movq	%r13, %rdi
	vpxorq	%ymm0, %ymm0, %ymm0

.Lp2_init_vec:
	cmpl	$4, %edi
	jb	.Lp2_init_tail
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	subq	$4, %rdi
	jmp	.Lp2_init_vec

.Lp2_init_tail:
	testq	%rdi, %rdi
	je	.Lp2_init_done
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%rdi
	jmp	.Lp2_init_tail

.Lp2_init_done:

	movq	%r14, %rax
	movq	%rbx, %rdx
	movq	%r8,  %rcx
	movq	%r12, %r11

.Lp2_row:
	testq	%r11, %r11
	je	.Lp2_done

	vmovsd	(%rdx), %xmm0
	vbroadcastsd	%xmm0, %ymm1
	movq	%r13, %rdi

.Lp2_inner_vec:
	cmpl	$4, %edi
	jb	.Lp2_inner_tail
	vmovupd	(%rax), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%rcx), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx)
	addq	$32, %rax
	addq	$32, %rcx
	subq	$4, %rdi
	jmp	.Lp2_inner_vec

.Lp2_inner_tail:
	testq	%rdi, %rdi
	je	.Lp2_row_done
.Lp2_inner_tail_loop:
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%rcx), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx)
	addq	$8, %rax
	addq	$8, %rcx
	decq	%rdi
	jmp	.Lp2_inner_tail_loop

.Lp2_row_done:
	addq	$8, %rdx
	decq	%r11
	jmp	.Lp2_row

.Lp2_done:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
