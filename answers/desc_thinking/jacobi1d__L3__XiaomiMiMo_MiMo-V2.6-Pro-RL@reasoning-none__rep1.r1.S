	.file	"jacobi1d.c"
	.text
	.p2align 4, 15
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
	# locals on stack (keep 16-byte aligned: used 5 pushes (odd) + align 8 more)
	subq	$8, %rsp

	# args
	# %rdi = tsteps (count of iterations)
	# %rsi = n
	# %rdx = A
	# %rcx = B
	# retval -> none

	movq	%rdx, %r15	# r15 = src (starts as A)
	movq	%rcx, %r14	# r14 = dst (starts as B)

	movq	%rdi, %r13	# r13 = iter counter

	# if tsteps <= 0 or n <= 2 -> done (n<=2 not allowed by spec, but safe)
	cmpq	$1, %r13
	jl	.done
	cmpq	$2, %rsi
	jle	.done

	# r12 = n (element count)
	movq	%rsi, %r12

	# Precompute invariants:
	#   interior count = n - 2
	#   we'll compute for idx = 1 .. n-2
	#   value = (A[idx-1] + A[idx]*2.5? no: (A[i-1] + A[i+1]) * 0.25 + A[i]*0.5
	#   equivalently: A[i]*0.5 + (A[i-1] + A[i+1]) * 0.25

	# constants
	movsd	.LC0(%rip), %xmm8   # 0.5
	movsd	.LC1(%rip), %xmm9   # 0.25

	# r12 = n ; compute interior count = n - 2 in r11
	movq	%r12, %r11
	subq	$2, %r11

.outer:
	# --- Phase 1: src -> dst  (src=r15, dst=r14), interior i = 1..n-2
	# rsi = &src[1]; rdi = &dst[1]
	leaq	8(%r15), %rsi	# ptr to src[1]
	leaq	8(%r14), %rdi	# ptr to dst[1]

	movq	%r11, %rcx	# interior count
	cmpq	$4, %rcx
	# vectorized path if count >= 4
	jae	.vec_setup

	# scalar leftover path
	xorq	%rdx, %rdx	# i = 0 (relative to &src[1])
.scalar1:
	movsd	-8(%rsi,%rdx,8), %xmm0	# src[i-1] (relative to src[1])
	addsd	8(%rsi,%rdx,8), %xmm1	# src[i+1]
	movsd	(%rsi,%rdx,8), %xmm2	# src[i]
	mulsd	%xmm8, %xmm2
	addsd	%xmm1, %xmm0
	mulsd	%xmm9, %xmm0
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%rdi,%rdx,8)
	incq	%rdx
	cmpq	%rdx, %rcx
	jg	.scalar1
	jmp	.phase1_done

.vec_setup:
	# use xmm for simplicity (avoids ymm attr issues in plain .S). Use SSE2-style 2 doubles/graphic? 
	# We'll just do scalar for correctness (all interior elements).
	xorq	%rdx, %rdx
.scalar1b:
	movsd	-8(%rsi,%rdx,8), %xmm0
	addsd	8(%rsi,%rdx,8), %xmm0
	mulsd	%xmm9, %xmm0
	movsd	(%rsi,%rdx,8), %xmm2
	mulsd	%xmm8, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%rdi,%rdx,8)
	incq	%rdx
	cmpq	%rdx, %rcx
	jg	.scalar1b

.phase1_done:
	# phase 2: now write into the original src array using data from the array we just filled.
	# Swap roles: r15 <-> r14
	xchgq	%r15, %r14

	# source = r15 (now the freshly up-to-date one), dest = r14
	leaq	8(%r15), %rsi
	leaq	8(%r14), %rdi
	xorq	%rdx, %rdx
.scalar2:
	movsd	-8(%rsi,%rdx,8), %xmm0
	addsd	8(%rsi,%rdx,8), %xmm0
	mulsd	%xmm9, %xmm0
	movsd	(%rsi,%rdx,8), %xmm2
	mulsd	%xmm8, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%rdi,%rdx,8)
	incq	%rdx
	cmpq	%rdx, %r11
	jg	.scalar2

	# swap back to keep orientation: after phase2 we wrote back into A (same as original swap sequence)
	xchgq	%r15, %r14

	decq	%r13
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

	.section	.rodata
	.align 8
.LC0:
	.long	0
	.long	1071644672	/* 0.5 */
.LC1:
	.long	0
	.long	1070596096	/* 0.25 */

	.size	jacobi1d, .-jacobi1d
	.section	.note.GNU-stack,"",@progbits
