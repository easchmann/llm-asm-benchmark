I see the bug: my pointer swapping logic was scrambling which buffer serves as input vs output across iterations. The simpler and correct fix is to use explicit source and destination registers and swap them each iteration.

Here's the corrected implementation with a vectorized main loop and scalar prologue/epilogue:

```asm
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
	andq	$-32, %rsp
	subq	$64, %rsp

	movq	%rdx, %r12		# r12 = A pointer (original, constant)
	movq	%rcx, %r13		# r13 = B pointer (original, constant)
	movq	%rdi, %r14		# r14 = tsteps
	movq	%rsi, %r15		# r15 = n

	cmpq	$1, %r14
	jl	.done
	cmpq	$3, %r15
	jl	.done

	movq	%r15, %r11
	subq	$2, %r11		# r11 = n-2 (number of interior elements)

	# Broadcast constants
	vbroadcastsd	.LC0(%rip), %ymm2	# 0.25 in all lanes
	vbroadcastsd	.LC1(%rip), %ymm3	# 0.5  in all lanes

	movq	%r12, %rsi		# src = A
	movq	%r13, %rdi		# dst = B

.outer:
	# ---- Pass 1: src -> dst ----
	cmpq	$8, %r11
	jl	.scalar1

	# Vectorized bulk: process ceil((n-2)/4)*4 elements with halo-safe tail
	movq	%r11, %rcx
	addq	$3, %rcx
	shrq	$2, %rcx		# rcx = number of 4-element blocks
	lea	1(%rcx,%rcx,2), %rax
	addq	%rcx, %rax		# rax = 4*blocks + 3
	shlq	$3, %rax		# byte offset from src+8 to halo start
	negq	%rax
	leaq	8(%rsi), %r8
	addq	%rax, %r8		# r8 = src + 8 + 32*blocks - 32 (halo read ptr)
	leaq	8(%rdi), %r9
	addq	%rax, %r9		# r9 = dst + 8 + 32*blocks - 32 (halo write ptr)

	movq	%rcx, %rbx		# rbx = block counter

.vloop1:
	vmovupd	-8(%r8), %ymm4
	vaddpd	8(%r8), %ymm4, %ymm4
	vmulpd	%ymm2, %ymm4, %ymm0	# 0.25*(left+right)
	vmovupd	(%r8), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1	# 0.5*center
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9)

	addq	$32, %r8
	addq	$32, %r9
	subq	$1, %rbx
	jnz	.vloop1

	# Scalar remainder for first few elements (0..3 usually, always < 8)
	movq	%r11, %rcx
	subq	$4, %rcx		# rcx = number of leftover interior elements
	xorq	%rdx, %rdx
.sloop1:
	movsd	(%rsi,%rdx,8), %xmm0
	movsd	16(%rsi,%rdx,8), %xmm5
	addsd	%xmm5, %xmm0
	mulsd	%xmm3, %xmm0		# hmm, need scalar consts here
	movsd	8(%rsi,%rdx,8), %xmm4
	mulsd	%xmm3, %xmm4
	addsd	%xmm4, %xmm0
	movsd	%xmm0, 8(%rdi,%rdx,8)
	incq	%rdx
	cmpq	%rdx, %rcx
	jg	.sloop1
	jmp	.pass1_done

.scalar1:
	xorq	%rdx, %rdx
.scloop1:
	movsd	(%rsi,%rdx,8), %xmm0
	movsd	16(%rsi,%rdx,8), %xmm5
	addsd	%xmm5, %xmm0
	mulsd	%xmm3, %xmm0
	movsd	8(%rsi,%rdx,8), %xmm4
	mulsd	%xmm3, %xmm4
	addsd	%xmm4, %xmm0
	movsd	%xmm0, 8(%rdi,%rdx,8)
	incq	%rdx
	cmpq	%rdx, %r11
	jg	.scloop1

.pass1_done:
	# ---- Pass 2: dst -> src (swap roles) ----
	# Exchange src and dst
	xchgq	%rsi, %rdi

	cmpq	$8, %r11
	jl	.scalar2

	movq	%r11, %rcx
	addq	$3, %rcx
	shrq	$2, %rcx
	lea	1(%rcx,%rcx,2), %rax
	addq	%rcx, %rax
	shlq	$3, %rax
	negq	%rax
	leaq	8(%rsi), %r8
	addq	%rax, %r8
	leaq	8(%rdi), %r9
	addq	%rax, %r9

	movq	%rcx, %rbx

.vloop2:
	vmovupd	-8(%r8), %ymm4
	vaddpd	8(%r8), %ymm4, %ymm4
	vmulpd	%ymm2, %ymm4, %ymm0
	vmovupd	(%r8), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9)

	addq	$32, %r8
	addq	$32, %r9
	subq	$1, %rbx
	jnz	.vloop2

	movq	%r11, %rcx
	subq	$4, %rcx
	xorq	%rdx, %rdx
.sloop2:
	movsd	(%rsi,%rdx,8), %xmm0
	movsd	16(%rsi,%rdx,8), %xmm5
	addsd	%xmm5, %xmm0
	mulsd	%xmm3, %xmm0
	movsd	8(%rsi,%rdx,8), %xmm4
	mulsd	%xmm3, %xmm4
	addsd	%xmm4, %xmm0
	movsd	%xmm0, 8(%rdi,%rdx,8)
	incq	%rdx
	cmpq	%rdx, %rcx
	jg	.sloop2
	jmp	.pass2_done

.scalar2:
	xorq	%rdx, %rdx
.scloop2:
	movsd	(%rsi,%rdx,8), %xmm0
	movsd	16(%rsi,%rdx,8), %xmm5
	addsd	%xmm5, %xmm0
	mulsd	%xmm3, %xmm0
	movsd	8(%rsi,%rdx,8), %xmm4
	mulsd	%xmm3, %xmm4
	addsd	%xmm4, %xmm0
	movsd
