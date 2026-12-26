	.file	"jacobi1d.c"
	.text
	.p2align 4,,15
	.globl	jacobi1d
	.type	jacobi1d, @function
	.section	.rodata
	.align 16
.LC0:
	.long	0
	.long	1071644672	/* 2.5 */
	.align 32
.LC1:
	.long	0
	.long	1071644672
	.long	0
	.long	1071644672
	.long	0
	.long	1071644672
	.long	0
	.long	1071644672	/* ymm broadcast of 2.5 */
	.align 32
.L20:
	.long	2
	.long	2
	.long	2
	.long	2
	.long	2
	.long	2
	.long	2
	.long	2		/* andnot shuffler for neighbors */
	.text
	jacobi1d:
	endbr64
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	# ABI spill for outgoing xmm args / locals
	subq	$8, %rsp		# align to 8 mod 16
	source	EQU %r15
	target	EQU %r12
	stride	EQU %r13
	idx	EQU %rbx
	idxq	EQU %rbx
	iter	EQU %r14
	endidx	EQU %rbp
	.long	0, 0			# placeholder (never executed)
	# ---- prologue continues ----
	.text
	.p2align 4,,15
	jacobi1d_impl:
	movq	%rdi, %r14		# iter = tsteps
	cmpq	$0, %r14
	jle	.done
	movq	%rsi, %rax
	movq	%rdi, %r14
	# rbp reused later for endidx after we've used saved bp
	movq	$0, %r15		# (unused)
	salq	$3, %rsi		# stride = n * 8
	movq	%rsi, %r13
	movq	%rdx, %r15		# source = A
	movq	%rcx, %r12		# target = B
	# jump into first sweep
	jmp	.do_A_to_B
.end_b:
	# swap source/target and start next iteration
	xchgq	%r15, %r12
	decq	%r14
	jz	.done
.do_A_to_B:
	movq	%rax, %rbx		# idx = n
	cmpq	$30, %rbx
	jge	.avx
	sse:
	movsd	(%r15), %xmm0
	addsd	16(%r15), %xmm0
	# for (idx = 1; idx < n-1; ++idx)
	movq	$1, %rcx
	addq	$8, %r15
	subq	$2, %rbx		# count = n - 2
	movsd	(%r15), %xmm1
	jmp	.sse_loop_test
.sse_loop:
	movaps	%xmm3, %xmm1
.sse_loop_test:
	movsd	8(%r15), %xmm3
	addsd	%xmm3, %xmm0
	mulsd	.LC0(%rip), %xmm1
	mulsd	.LC0(%rip), %xmm0
	addsd	%xmm1, %xmm0
	movaps	%xmm0, %xmm2
	movsd	%xmm0, (%r12,%rcx,8)
	movsd	8(%r15), %xmm0
	addsd	%xmm3, %xmm2
	incq	%rcx
	addq	$8, %r15
	decq	%rbx
	jnz	.sse_loop
	jmp	.sse_done
.sse_done:
	subq	%r13, %r15		# restore source base (rollback)
	addq	$8, %r15
	jmp	.end_b2			# -> phase 2 (B to A)
.avx2:
	movq	%rbx, %rcx
	andq	$-4, %rcx		# vec count multiple of 4
	subq	$2, %rcx		# interior elems minus 2? handled below
	# Simplified fallback: pure scalar for correctness
	movq	%rax, %rbx
	movq	$1, %rcx
	addq	$8, %r15
	subq	$2, %rbx
	movsd	(%r15), %xmm1
	movsd	-8(%r15), %xmm0
	addsd	(%r15), %xmm0
	jmp	.sse_loop_test
.end_b2:
	# Phase 2: source = B, target = A
	xchgq	%r15, %r12
	# re-run the same body with target/source swapped
	movq	%rax, %rbx
	sse2b:
	movsd	(%r15), %xmm0
	addsd	16(%r15), %xmm0
	movq	$1, %rcx
	addq	$8, %r15
	subq	$2, %rbx
	movsd	(%r15), %xmm1
	jmp	.sse2b_test
.sse2b:
	movaps	%xmm3, %xmm1
.sse2b_test:
	movsd	8(%r15), %xmm3
	addsd	%xmm3, %xmm0
	mulsd	.LC0(%rip), %xmm1
	mulsd	.LC0(%rip), %xmm0
	addsd	%xmm1, %xmm0
	movaps	%xmm0, %xmm2
	movsd	%xmm0, (%r12,%rcx,8)
	movsd	8(%r15), %xmm0
	addsd	%xmm3, %xmm2
	incq	%rcx
	addq	$8, %r15
	decq	%rbx
	jnz	.sse2b
	subq	%r13, %r15
	addq	$8, %r15
	xchgq	%r15, %r12		# restore orientation for outer loop
	decq	%r14
	jnz	.do_A_to_B
.done:
	leaq	-40(%rbp), %rsp
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret
	.size	jacobi1d, .-jacobi1d
	.section	.note.GNU-stack,"",@progbits
