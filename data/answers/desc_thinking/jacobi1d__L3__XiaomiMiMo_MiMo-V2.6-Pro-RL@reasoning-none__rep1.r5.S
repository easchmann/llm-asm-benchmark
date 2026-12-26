	.file	"jacobi1d.c"
	.text
	.p2align 4,,15
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	endbr64
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	movq	%rdx, %r12		# r12 = A pointer
	movq	%rcx, %r13		# r13 = B pointer
	movq	%rdi, %r14		# r14 = tsteps
	movq	%rsi, %r15		# r15 = n

	cmpq	$1, %r14
	jl	.done
	cmpq	$3, %r15
	jl	.done

	movq	%r15, %r11
	subq	$2, %r11		# r11 = number of interior elements

	# Scalar constant 0.5 in ymm3 lanes
	vbroadcastsd	.LC0(%rip), %ymm3

	movq	%r12, %rsi		# src = A
	movq	%r13, %rdi		# dst = B

.outer:
	# ---- Writes to dst from src ----
	cmpq	$8, %r11
	jl	.scalar

	# Vectorized bulk: blocks = floor((n-2)/4), covering floor((n-2)/4)*4 elements
	movq	%r11, %rcx
	shrq	$2, %rcx		# rcx = blocks (>=2 here since n-2>=8)
	leaq	8(%rsi), %r8		# r8 = &src[1]
	leaq	8(%rdi), %r9		# r9 = &dst[1]
	movq	%rcx, %rbx		# rbx = block counter

.vloop:
	vmovupd	-8(%r8), %ymm4
	vaddpd	8(%r8), %ymm4, %ymm4	# left + right
	vmovupd	(%r8), %ymm1
	vaddpd	%ymm1, %ymm4, %ymm4	# left + center + right
	vmulpd	%ymm3, %ymm4, %ymm0	# 0.5 * (left+center+right)
	vmovsd	%xmm0, %xmm0, %xmm0	# Nope, just keep whole ymm
	vmovupd	%ymm0, (%r9)

	addq	$32, %r8
	addq	$32, %r9
	subq	$1, %rbx
	jnz	.vloop

	# Scalar remainder: elements blocks*4 .. n-3 (count = (n-2) % 4, but at least we start at blocks*4)
	movq	%r11, %r10
	movq	%r11, %rcx
	shrq	$2, %rcx
	leaq	(,%rcx,4), %rax		# rax = blocks*4
	subq	%rax, %r10		# r10 = leftover count (0..3)
	testq	%r10, %r10
	jz	.pass_done
	leaq	(%rsi,%rax,8), %r8	# r8 = &src[1 + blocks*4]
	leaq	(%rdi,%rax,8), %r9	# r9 = &dst[1 + blocks*4]

.sloop:
	vmovsd	-8(%r8), %xmm0
	vaddsd	8(%r8), %xmm0, %xmm0
	vmovsd	(%r8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm3, %xmm0, %xmm0	# 0.5 * (left+center+right)
	vmovsd	%xmm0, (%r9)

	addq	$8, %r8
	addq	$8, %r9
	subq	$1, %r10
	jnz	.sloop

.pass_done:
	# Swap roles
	xchgq	%rsi, %rdi

	# Decrement tsteps and loop
	subq	$1, %r14
	jnz	.outer

	jmp	.done		# second pass: same vs scalar? pass_done common, good

.scalar:
	xorq	%r10, %r10
.scloop:
	movsd	(%rsi,%r10,8), %xmm0
	addsd	16(%rsi,%r10,8), %xmm0
	addsd	8(%rsi,%r10,8), %xmm0
	mulsd	%xmm3, %xmm0
	movsd	%xmm0, 8(%rdi,%r10,8)
	incq	%r10
	cmpq	%r10, %r11
	jg	.scloop

	# Swap roles
	xchgq	%rsi, %rdi

	subq	$1, %r14
	jnz	.outer

.done:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.p2align 3
.LC0:
	.long	0
	.long	1071644672		# 0.5 as double
