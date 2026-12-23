	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	vbroadcastsd	.LC0(%rip), %ymm15	# ymm15 = 0.2 in all lanes

	# -------- setup --------
	leaq	(%rdi,%rdi), %r8	# r8  = 2*tsteps  (pass counter)
	leaq	0(,%rsi,8), %r9		# r9  = 8*n     (row stride in bytes)
	leaq	-2(%rsi), %r12		# r12 = n-2     (interior width/height)
	movq	%r12, %r13
	shrq	$2, %r13
	shlq	$5, %r13
	addq	$8, %r13		# r13 = vend = 8 + 32*((n-2)>>2)
	movq	%r9, %rax
	subq	$8, %rax
	movq	%rax, -8(%rsp)		# send = 8*n - 8 (scalar loop end)
	movq	%rdx, %r10		# r10 = src (starts as A)
	movq	%rcx, %r11		# r11 = dst (starts as B)

	# -------- pass loop: runs 2*tsteps times --------
.Lpass:
	leaq	(%r10,%r9), %rax	# rax = &src[1][...]   center row
	movq	%r10, %rsi		# rsi = &src[0][...]   up row
	leaq	(%rax,%r9), %rdi	# rdi = &src[2][...]   down row
	leaq	(%r11,%r9), %rbx	# rbx = &dst[1][...]
	movq	%r12, %rdx		# rdx = row counter = n-2

	# -------- row loop: i = 1 .. n-2 --------
.Lrow:
	movl	$8, %ecx		# rcx = byte offset, j = 1

	# -------- vector column loop: 4 doubles per iteration --------
.Lvec:
	cmpq	%r13, %rcx
	jae	.Lscalar
	vmovupd	(%rax,%rcx), %ymm0	# center
	vaddpd	-8(%rax,%rcx), %ymm0, %ymm0	# + left
	vaddpd	8(%rax,%rcx), %ymm0, %ymm0	# + right
	vaddpd	(%rsi,%rcx), %ymm0, %ymm0	# + up
	vaddpd	(%rdi,%rcx), %ymm0, %ymm0	# + down
	vmulpd	%ymm15, %ymm0, %ymm0	# * 0.2
	vmovupd	%ymm0, (%rbx,%rcx)	# dst[i][j..j+3]
	addq	$32, %rcx
	jmp	.Lvec

	# -------- scalar tail loop: (n-2) mod 4 columns --------
.Lscalar:
	cmpq	-8(%rsp), %rcx
	jae	.Lrowend
	vmovsd	(%rax,%rcx), %xmm0	# center
	vaddsd	-8(%rax,%rcx), %xmm0, %xmm0	# + left
	vaddsd	8(%rax,%rcx), %xmm0, %xmm0	# + right
	vaddsd	(%rsi,%rcx), %xmm0, %xmm0	# + up
	vaddsd	(%rdi,%rcx), %xmm0, %xmm0	# + down
	vmulsd	%xmm15, %xmm0, %xmm0	# * 0.2
	vmovsd	%xmm0, (%rbx,%rcx)	# dst[i][j]
	addq	$8, %rcx
	jmp	.Lscalar

.Lrowend:
	addq	%r9, %rax		# advance all four row pointers
	addq	%r9, %rsi
	addq	%r9, %rdi
	addq	%r9, %rbx
	subq	$1, %rdx
	jne	.Lrow

	xchgq	%r10, %r11		# swap src/dst for next pass
	subq	$1, %r8
	jne	.Lpass

	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.rodata.cst8,"aM",@progbits,8
	.align 8
.LC0:
	.double	0.2

	.section	.note.GNU-stack,"",@progbits
