# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI: rdi = tsteps, rsi = n, rdx = A, rcx = B
# Uses SSE2 (packed double, 2 elements per iteration) with a scalar tail.
# Per-element operation order matches 0.2 * (c + left + right + down + up).

	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13

	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rdx, %r8              # r8  = src (starts as A)
	movq	%rcx, %r9              # r9  = dst (starts as B)
	leaq	(,%rsi,8), %rbx        # rbx = row stride in bytes (n*8)
	leaq	-2(%rsi), %rbp         # rbp = n-2  (last interior index)
	leaq	-3(%rsi), %r10         # r10 = n-3  (last j for a full pair)

	movsd	.LC0(%rip), %xmm15
	unpcklpd	%xmm15, %xmm15     # xmm15 = {0.2, 0.2}

	addq	%rdi, %rdi             # rdi = 2*tsteps phases (A->B, B->A alternating)

.Lphase:
	movq	$1, %r11               # i = 1
.Lrow:
	cmpq	%rbp, %r11
	jg	.Lrow_end

	movq	%r11, %rax
	imulq	%rbx, %rax             # rax = i*stride
	leaq	(%r9,%rax), %rdx       # rdx = dst row i
	addq	%r8, %rax              # rax = src row i
	leaq	(%rax,%rbx), %r12      # r12 = src row i+1 (down)
	movq	%rax, %r13
	subq	%rbx, %r13             # r13 = src row i-1 (up)

	movq	$1, %rcx               # j = 1

.Lvec:
	cmpq	%r10, %rcx
	jg	.Ltail
	movupd	(%rax,%rcx,8), %xmm0       # center
	movupd	-8(%rax,%rcx,8), %xmm1     # left
	addpd	%xmm1, %xmm0
	movupd	8(%rax,%rcx,8), %xmm1      # right
	addpd	%xmm1, %xmm0
	movupd	(%r12,%rcx,8), %xmm1       # down
	addpd	%xmm1, %xmm0
	movupd	(%r13,%rcx,8), %xmm1       # up
	addpd	%xmm1, %xmm0
	mulpd	%xmm15, %xmm0
	movupd	%xmm0, (%rdx,%rcx,8)
	addq	$2, %rcx
	jmp	.Lvec

.Ltail:
	cmpq	%rbp, %rcx
	jg	.Lrow_next
	movsd	(%rax,%rcx,8), %xmm0
	addsd	-8(%rax,%rcx,8), %xmm0
	addsd	8(%rax,%rcx,8), %xmm0
	addsd	(%r12,%rcx,8), %xmm0
	addsd	(%r13,%rcx,8), %xmm0
	mulsd	%xmm15, %xmm0
	movsd	%xmm0, (%rdx,%rcx,8)

.Lrow_next:
	incq	%r11
	jmp	.Lrow

.Lrow_end:
	xchgq	%r8, %r9               # swap roles of A and B
	decq	%rdi
	jnz	.Lphase

.Ldone:
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata
	.align	8
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
