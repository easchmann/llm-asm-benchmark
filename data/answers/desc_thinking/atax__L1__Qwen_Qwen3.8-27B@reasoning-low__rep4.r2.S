	.globl atax
	.text
	.type atax, @function
atax:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10

	movq	%rdi, %r12		# m
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A
	movq	%rcx, %r15		# x
	movq	%r8, %rbx		# y
	movq	%r9, %r10		# tmp

	# === Zero y (n doubles) ===
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%r13, %rcx
	xorq	%rax, %rax
	shrq	$2, %rcx
.Lzero4:
	vmovupd	%ymm0, (%rbx,%rax,32)
	addq	$1, %rax
	decq	%rcx
	jne	.Lzero4
	# rax = n/4; remainder starts at byte offset rax*32
	movq	%r13, %rcx
	andq	$3, %rcx
	leaq	(%rbx,%rax,32), %rax
.Lzero_rem:
	testq	%rcx, %rcx
	je	.Lzero_done
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%rcx
	jmp	.Lzero_rem
.Lzero_done:

	# === Main loop: for i = 0; i < m; i++ ===
	xorq	%r11, %r11		# i = 0
	movq	%r14, %rsi		# rsi = A row pointer (running)

.Louter:
	cmpq	%r12, %r11
	je	.Lfinish

	leaq	(%r10,%r11,8), %r8	# r8 = &tmp[i]

	# --- Phase 1: tmp[i] = dot(A[i,*], x) ---
	movq	%rsi, %rax		# rax = &A[i*n]
	vpxor	%ymm0, %ymm0, %ymm0	# acc = 0
	movq	%r15, %r9		# r9 = x
	movq	%r13, %rdx
	shrq	$2, %rdx		# n/4 iterations
.Ldot4:
	vmovupd	(%rax), %ymm2
	vmulpd	(%r9), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rax
	addq	$32, %r9
	decq	%rdx
	jne	.Ldot4
	# Remainder: n%4 scalar elements
	movq	%r13, %rcx
	andq	$3, %rcx
.Ldot_rem:
	testq	%rcx, %rcx
	je	.Ldot_reduce
	vmulsd	(%rax), %xmm2, %xmm2
	vmulsd	(%r9), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %rax
	addq	$8, %r9
	decq	%rcx
	jmp	.Ldot_rem
.Ldot_reduce:
	# Reduce ymm0=[d0,d1,d2,d3] to scalar sum
	vextractf128 $1, %ymm0, %xmm1	# xmm1 = [d2, d3]
	vaddpd	%xmm0, %xmm1, %xmm0		# xmm0 = [d0+d2, d1+d3]
	shufpd	$1, %xmm0, %xmm1		# xmm1 = [d1+d3, d0+d2]
	vaddpd	%xmm0, %xmm1, %xmm0		# xmm0 = [sum, sum]
	vmovsd	%xmm0, (%r8)		# store tmp[i]

	# --- Phase 2: y[j] += A[i,j] * tmp[i] for j = 0..n-1 ---
	movq	%rsi, %rax		# rax = &A[i*n]
	vbroadcastsd	(%r8), %ymm0	# ymm0 = [tmp[i]]*4
	movq	%rbx, %r9		# r9 = y
	movq	%r13, %rdx
	shrq	$2, %rdx		# n/4 iterations
.Lop4:
	vmovupd	(%rax), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%r9), %ymm1, %ymm1
	vmovupd	%ymm1, (%r9)
	addq	$32, %rax
	addq	$32, %r9
	decq	%rdx
	jne	.Lop4
	# Remainder
	movq	%r13, %rcx
	andq	$3, %rcx
.Lop_rem:
	testq	%rcx, %rcx
	je	.Lop_next
	vmulsd	(%rax), %xmm0, %xmm1	# xmm1 = A[i,j] * tmp[i]
	vaddsd	(%r9), %xmm1, %xmm1	# xmm1 = y[j] + A[i,j]*tmp[i]
	vmovsd	%xmm1, (%r9)
	addq	$8, %rax
	addq	$8, %r9
	decq	%rcx
	jmp	.Lop_rem
.Lop_next:
	# Advance to next row
	incq	%r11
	leaq	(%rsi,%r13,8), %rsi
	jmp	.Louter

.Lfinish:
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size atax, .-atax
