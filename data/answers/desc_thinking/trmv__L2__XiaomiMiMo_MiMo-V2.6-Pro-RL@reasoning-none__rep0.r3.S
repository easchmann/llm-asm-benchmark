	.text
	.globl	trmv
	.type	trmv, @function
	.p2align	4
trmv:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx
	andq	$-32, %rsp

	testq	%rdi, %rdi
	jle	.Lbail

	movq	%rdi, %r12			# r12 = n
	movq	%rsi, %r13			# r13 = L
	movq	%rdx, %r14			# r14 = x
	movq	%rcx, %r15			# r15 = y

	xorl	%ebx, %ebx			# i = 0

.Lrow:
	movq	%rbx, %rax
	imulq	%r12, %rax			# i*n
	leaq	(%r13,%rax,8), %rsi		# &L[i,0]

	# ---- sum over j=0..i  ----
	xorpd	%xmm2, %xmm2			# even acc (4 wide, low)
	xorpd	%xmm3, %xmm3			# even acc (4 wide, high)
	xorpd	%xmm6, %xmm6			# odd acc (4 wide, low)
	xorpd	%xmm7, %xmm7			# odd acc (4 wide, high)

	leaq	8(%r10), %rax
	xorl	%r10d, %r10d			# k = 0

	# i+1 columns
	movq	%rbx, %rax
	incq	%rax				# cols = i+1
	movq	%rax, %r9			# r9 = cols

	# handle in 8-column chunks while k+8 <= cols
.Lk8:
	leaq	8(%rax), %rax			# k+8
	cmpq	%r9, %rax
	ja	.Ltail
	vmovupd	(%rsi,%r10,8), %ymm0
	vmovupd	(%r14,%r10,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm0
	testq	$4, %r10			# k/4 parity
	jnz	1f
	vaddpd	%ymm0, %ymm2, %ymm2
	jmp	2f
1:	vaddpd	%ymm0, %ymm3, %ymm3
2:	addq	$8, %r10
	addq	$8, %rax
	leaq	8(%rax), %rcx
	cmpq	%r9, %rcx
	ja	.Ltail
	vmovupd	(%rsi,%r10,8), %ymm0
	vmovupd	(%r14,%r10,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm0
	testq	$4, %r10
	jnz	3f
	vaddpd	%ymm0, %ymm2, %ymm2
	jmp	4f
3:	vaddpd	%ymm0, %ymm3, %ymm3
4:	addq	$8, %r10
	addq	$8, %rax
	leaq	8(%rax), %rcx
	cmpq	%r9, %rcx
	ja	.Ltail
	vmovupd	(%rsi,%r10,8), %ymm0
	vmovupd	(%r14,%r10,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm0
	testq	$4, %r10
	jnz	5f
	vaddpd	%ymm0, %ymm2, %ymm2
	jmp	6f
5:	vaddpd	%ymm0, %ymm3, %ymm3
6:	addq	$8, %r10
	addq	$8, %rax
	leaq	8(%rax), %rcx
	cmpq	%r9, %rcx
	ja	.Ltail
	vmovupd	(%rsi,%r10,8), %ymm0
	vmovupd	(%r14,%r10,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm0
	testq	$4, %r10
	jnz	7f
	vaddpd	%ymm0, %ymm2, %ymm2
	jmp	.Lk8
7:	vaddpd	%ymm0, %ymm3, %ymm3
	jmp	.Lk8

.Ltail:
	cmpq	%r9, %r10
	jae	.Ldone
	# scalar tail
	xorpd	%xmm5, %xmm5
.Ltail_loop:
	vmovsd	(%rsi,%r10,8), %xmm0
	vmulsd	(%r14,%r10,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5
	incq	%r10
	cmpq	%r9, %r10
	jb	.Ltail_loop
	jmp	.Lreduce

.Ldone:
	xorpd	%xmm5, %xmm5

.Lreduce:
	vextractf128	$1, %ymm2, %xmm0
	vaddpd	%xmm0, %xmm2, %xmm2
	vextractf128	$1, %ymm3, %xmm0
	vaddpd	%xmm0, %xmm3, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vextractf128	$1, %ymm6, %xmm0
	vaddpd	%xmm0, %xmm6, %xmm6
	vextractf128	$1, %ymm7, %xmm0
	vaddpd	%xmm0, %xmm7, %xmm7
	vaddpd	%xmm7, %xmm6, %xmm6
	vaddpd	%xmm6, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm5, %xmm2, %xmm2
	vmovsd	%xmm2, (%r15,%rbx,8)

	incq	%rbx
	cmpq	%r12, %rbx
	jl	.Lrow

.Lbail:
	movq	%rbp, %rsp
	subq	$40, %rsp
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret
	.size	trmv, .-trmv
