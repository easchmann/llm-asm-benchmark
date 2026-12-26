	.text
	.globl trmm
	.type trmm, @function

trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi=m, rsi=n, rdx=A, rcx=B, xmm0=alpha
	movq	%rdi, %r13              # r13 = m
	movq	%rsi, %r12              # r12 = n
	andq	$-4, %r12               # r12 = n & -4

	vbroadcastsd	%xmm0, %ymm0    # ymm0 = broadcast alpha

	xorl	%r14d, %r14d            # r14 = i = 0

.trmm_i:
	cmpq	%r13, %r14
	jge	.trmm_done

	# r15 = &B[i][0] = B + 8*i*n
	movq	%r14, %rax
	imulq	%rsi, %rax
	imulq	$8, %rax
	leaq	(%rcx, %rax), %r15

	# k = i + 1
	leaq	1(%r14), %r11

.trmm_k:
	cmpq	%r13, %r11
	jge	.trmm_scale

	# r10 = &A[k][i] = A + 8*(k*m + i)
	movq	%r11, %rax
	imulq	%r13, %rax
	addq	%r14, %rax
	shlq	$3, %rax
	leaq	(%rdx, %rax), %r10

	# r10b (use rax temporarily, but save in a reg) = &B[k][0] = B + 8*k*n
	# Use r10 for &A[k][i], and compute &B[k][0] into a temp
	# Let's use r10 = &A[k][i], and store &B[k][0] in r11? No r11 is k.
	# Let me just recompute or use rax.
	# Actually, let me save &B[k][0] in r10 and use a different reg for A.
	# r10 = &B[k][0], and load A[k][i] directly.

	# &B[k][0]
	movq	%r11, %rax
	imulq	%rsi, %rax
	imulq	$8, %rax
	leaq	(%rcx, %rax), %r10      # r10 = &B[k][0]

	# Load and broadcast A[k][i]
	# &A[k][i] = rdx + 8*(r11*r13 + r14)
	movq	%r11, %rax
	imulq	%r13, %rax
	addq	%r14, %rax
	shlq	$3, %rax
	leaq	(%rdx, %rax), %rax
	vmovsd	(%rax), %xmm2
	vbroadcastsd	%xmm2, %ymm2

	# Vector part: j = 0, 4, ..., r12-4
	xorl	%rbx, %rbx
.trmm_vec:
	cmpq	%r12, %rbx
	jge	.trmm_tail
	vmovupd	(%r15, %rbx, 8), %ymm3
	vmovupd	(%r10, %rbx, 8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r15, %rbx, 8)
	addq	$4, %rbx
	jmp	.trmm_vec

.trmm_tail:
	# r10 = &B[k][0], rbx = r12 (start of scalar tail)
	movq	%r12, %rbx
	trmm_tail:
	cmpq	%rsi, %rbx
	jge	.trmm_next_k
	movsd	(%r15, %rbx, 8), %xmm3
	movsd	(%r10, %rbx, 8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	movsd	%xmm3, (%r15, %rbx, 8)
	addq	$1, %rbx
	jmp	.trmm_tail

.trmm_next_k:
	addq	$1, %r11
	jmp	.trmm_k

.trmm_scale:
	# Scale row i by alpha
	xorl	%rbx, %rbx
.trmm_scale_vec:
	cmpq	%r12, %rbx
	jge	.trmm_scale_tail
	vmovupd	(%r15, %rbx, 8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r15, %rbx, 8)
	addq	$4, %rbx
	jmp	.trmm_scale_vec

.trmm_scale_tail:
	movq	%r12, %rbx
.trmm_scale_tail_loop:
	cmpq	%rsi, %rbx
	jge	.trmm_next_i
	movsd	(%r15, %rbx, 8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	movsd	%xmm3, (%r15, %rbx, 8)
	addq	$1, %rbx
	jmp	.trmm_scale_tail_loop

.trmm_next_i:
	addq	$1, %r14
	jmp	.trmm_i

.trmm_done:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size trmm, .-trmm
