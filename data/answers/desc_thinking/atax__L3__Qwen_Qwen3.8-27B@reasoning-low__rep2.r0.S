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
	# %r8 = y base (used as pointer, not modified)

	# ========== Phase 1: tmp = A * x ==========
	# tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]

	movq	%r14, %rax		# rax = row pointer
	movq	%rbx, %rdx		# rdx = tmp write pointer
	movq	%r12, %r11		# r11 = row counter (m)

.Lp1_row:
	testq	%r11, %r11
	je	.Lp1_done

	# Dot product of row (%rax) with x (%r15), length %r13
	vpxorq	%ymm0, %ymm0, %ymm0		# ymm0 = 0 (main accumulator)
	vxorps	%xmm3, %xmm3, %xmm3		# xmm3 = 0 (tail accumulator)
	movq	%r13, %rdi			# rdi = remaining elements
	movq	%rax, %rsi			# rsi = row element ptr
	movq	%r15, %rcx			# rcx = x element ptr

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
	# Horizontal sum of ymm0 = [a, b, c, d] -> a+b+c+d
	vextractf128	$1, %ymm0, %xmm1		# xmm1 = [c, d]
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = [a+c, b+d]
	unpckhpd	%xmm0, %xmm1			# xmm1 = [b+d, b+d]
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0[0] = a+b+c+d
	vaddsd	%xmm3, %xmm0, %xmm0		# add tail sum

	# Store result to tmp[i]
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdx				# next tmp slot
	leaq	(%rax, %r13, 8), %rax		# next row
	decq	%r11
	jmp	.Lp1_row

.Lp1_done:

	# ========== Phase 2: y = A^T * tmp ==========
	# y[j] = sum_{i=0}^{m-1} A[i*n+j] * tmp[i]
	# Strategy: zero y, then for each row i add A[i*n+j]*tmp[i] to y[j]

	# Zero out y[0..n-1]
	movq	%r8, %rax			# rax = y pointer
	movq	%r13, %rdi			# rdi = n
	vpxorq	%ymm0, %ymm0, %ymm0		# ymm0 = 0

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

	# Accumulate: for each row i, y[j] += A[i*n+j] * tmp[i]
	movq	%r14, %rax			# rax = row pointer (A)
	movq	%rbx, %rdx			# rdx = tmp pointer
	movq	%r8,  %rcx			# rcx = y pointer
	movq	%r12, %r11			# r11 = row counter (m)

.Lp2_row:
	testq	%r11, %r11
	je	.Lp2_done

	vmovsd	(%rdx), %xmm0			# xmm0 = tmp[i]
	vbroadcastsd	%xmm0, %ymm1		# ymm1 = [tmp[i], tmp[i], tmp[i], tmp[i]]

	movq	%r13, %rdi			# rdi = n

.Lp2_inner_vec:
	cmpl	$4, %edi
	jb	.Lp2_inner_tail
	vmovupd	(%rax), %ymm2			# ymm2 = A[i*n+j .. j+3]
	vmulpd	%ymm1, %ymm2, %ymm2		# ymm2 *= tmp[i]
	vaddpd	%ymm2, (%rcx), %ymm2		# ymm2 += y[j..j+3]
	vmovupd	%ymm2, (%rcx)			# store back
	addq	$32, %rax
	addq	$32, %rcx
	subq	$4, %rdi
	jmp	.Lp2_inner_vec

.Lp2_inner_tail:
	testq	%rdi, %rdi
	je	.Lp2_row_done
.Lp2_inner_tail_loop:
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2		# xmm2 = A[i*n+j] * tmp[i]
	vaddsd	%xmm2, (%rcx), %xmm2
	vmovsd	%xmm2, (%rcx)
	addq	$8, %rax
	addq	$8, %rcx
	decq	%rdi
	jmp	.Lp2_inner_tail_loop

.Lp2_row_done:
	addq	$8, %rdx				# next tmp element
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
