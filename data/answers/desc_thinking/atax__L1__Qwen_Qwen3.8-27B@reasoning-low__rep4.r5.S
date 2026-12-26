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
	pushq	%r11

	movq	%rdi, %r12		# m
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A
	movq	%rcx, %r15		# x
	movq	%r8,  %rbx		# y
	movq	%r9,  %r10		# tmp

	# === Zero y (n doubles) ===
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%r13, %rcx
	shrq	$2, %rcx
	movq	$0, %rax
	cmpq	$0, %rcx
	je	.Lzero_rem
.Lzero4:
	vmovupd	%ymm0, (%rbx,%rax)
	addq	$32, %rax
	decq	%rcx
	jne	.Lzero4
.Lzero_rem:
	movq	%r13, %rcx
	andq	$3, %rcx
	testq	%rcx, %rcx
	je	.Lzero_done
.Lzero_rem_loop:
	vmovsd	%xmm0, (%rbx,%rax)
	addq	$8, %rax
	decq	%rcx
	jne	.Lzero_rem_loop
.Lzero_done:

	# === Main loop: for i = 0; i < m; i++ ===
	xorq	%r11, %r11		# i = 0
	movq	%r14, %rsi		# rsi = A base (running row pointer)

.Louter:
	cmpq	%r12, %r11
	je	.Lfinish

	leaq	(%r10,%r11,8), %r8	# r8 = &tmp[i]

	# --- Phase 1: tmp[i] = dot(A[i,*], x) ---
	movq	%rsi, %rax		# rax = &A[i*n]
	vpxor	%ymm0, %ymm0, %ymm0	# acc = 0
	movq	%r15, %r9		# r9 = x
	movq	%r13, %rdx
	shrq	$2, %rdx
	testq	%rdx, %rdx
	je	.Ldot_rem
.Ldot4:
	vmovupd	(%rax), %ymm2
	vmovupd	(%r9), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rax
	addq	$32, %r9
	decq	%rdx
	jne	.Ldot4
.Ldot_rem:
	movq	%r13, %rcx
	andq	$3, %rcx
	testq	%rcx, %rcx
	je	.Ldot_reduce
.Ldot_rem_loop:
	vmovsd	(%rax), %xmm2
	vmovsd	(%r9), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$8, %rax
	addq	$8, %r9
	decq	%rcx
	jne	.Ldot_rem_loop
.Ldot_reduce:
	# Reduce ymm0=[d0,d1,d2,d3] to scalar sum in low element
	vextractf128 $1, %ymm0, %xmm1	# xmm1 = [d2, d3]
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = [d0+d2, d1+d3]
	shufpd	$1, %xmm0, %xmm1		# xmm1 = [d1+d3, d0+d2]
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = [sum, sum]
	vmovsd	%xmm0, (%r8)		# store tmp[i]

	# --- Phase 2: y[j] += A[i,j] * tmp[i] for j = 0..n-1 ---
	movq	%rsi, %rax		# rax = &A[i*n]
	vbroadcastsd	(%r8), %ymm0	# ymm0 = [tmp[i]]*4
	movq	%rbx, %r9		# r9 = y
	movq	%r13, %rdx
	shrq	$2, %rdx
	testq	%rdx, %rdx
	je	.Lop_rem
.Lop4:
	vmovupd	(%rax), %ymm1
	vmovupd	(%r9), %ymm3
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1
	vmovupd	%ymm1, (%r9)
	addq	$32, %rax
	addq	$32, %r9
	decq	%rdx
	jne	.Lop4
.Lop_rem:
	movq	%r13, %rcx
	andq	$3, %rcx
	testq	%rcx, %rcx
	je	.Lop_next
.Lop_rem_loop:
	vmovsd	(%rax), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r9), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm1
	vmovsd	%xmm1, (%r9)
	addq	$8, %rax
	addq	$8, %r9
	decq	%rcx
	jne	.Lop_rem_loop
.Lop_next:
	# Advance to next row
	incq	%r11
	leaq	(%rsi,%r13,8), %rsi
	jmp	.Louter

.Lfinish:
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size atax, .-atax
