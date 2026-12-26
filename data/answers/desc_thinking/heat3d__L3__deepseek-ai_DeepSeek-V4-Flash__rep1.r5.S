	.text
	.globl heat3d
	.type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r15		# tsteps
	mov	%rsi, %r14		# n
	mov	%rdx, %r13		# A
	mov	%rcx, %r12		# B

	lea	-2(%r14), %rbx		# n-2 loop bound
	imul	%r14, %r14, %r10	# n*n

	movsd	.LC0(%rip), %xmm15	# 0.125

	mov	%r15, %rax
	test	%rax, %rax
	jz	.done

.tstep_loop:
	# A -> B
	call	.heat_half_a_to_b
	# B -> A
	call	.heat_half_b_to_a
	dec	%rax
	jnz	.tstep_loop
	jmp	.done

.done:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	leave
	ret
	.size heat3d, .-heat3d

# A -> B
.heat_half_a_to_b:
	push	%rbp
	mov	%rsp, %rbp

	mov	$1, %rdi
.Li_loop_a:
	cmp	%rbx, %rdi
	jg	.Li_done_a

	mov	$1, %rsi
.Lj_loop_a:
	cmp	%rbx, %rsi
	jg	.Lj_done_a

	mov	%rdi, %rax
	imul	%r10, %rax		# i*n^2
	mov	%rsi, %rcx
	imul	%r14, %rcx		# j*n
	add	%rax, %rcx
	lea	(%r13,%rcx,8), %r8	# A base
	lea	(%r12,%rcx,8), %r9	# B base

	mov	$1, %rdx
.Lk_loop_a:
	cmp	%rbx, %rdx
	jg	.Lk_done_a

	movsd	(%r8,%rdx,8), %xmm0	# center
	movapd	%xmm0, %xmm1

	# i-1
	mov	%r8, %rax
	sub	%r10, %rax
	movsd	(%rax,%rdx,8), %xmm2
	addsd	%xmm2, %xmm1

	# i+1
	mov	%r8, %rax
	add	%r10, %rax
	movsd	(%rax,%rdx,8), %xmm2
	addsd	%xmm2, %xmm1

	# j-1
	mov	%r8, %rax
	sub	%r14, %rax
	movsd	(%rax,%rdx,8), %xmm2
	addsd	%xmm2, %xmm1

	# j+1
	mov	%r8, %rax
	add	%r14, %rax
	movsd	(%rax,%rdx,8), %xmm2
	addsd	%xmm2, %xmm1

	# k-1
	lea	-8(%r8,%rdx,8), %rax
	movsd	(%rax), %xmm2
	addsd	%xmm2, %xmm1

	# k+1
	lea	8(%r8,%rdx,8), %rax
	movsd	(%rax), %xmm2
	addsd	%xmm2, %xmm1

	# 6*center = xmm2
	movapd	%xmm0, %xmm2
	addsd	%xmm2, %xmm2	# 2*center
	addsd	%xmm2, %xmm2	# 4*center
	addsd	%xmm0, %xmm2	# 5*center
	addsd	%xmm0, %xmm2	# 6*center
	subsd	%xmm2, %xmm1	# sum - 6*center

	mulsd	%xmm15, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r9,%rdx,8)

	inc	%rdx
	jmp	.Lk_loop_a
.Lk_done_a:
	inc	%rsi
	jmp	.Lj_loop_a
.Lj_done_a:
	inc	%rdi
	jmp	.Li_loop_a
.Li_done_a:
	leave
	ret

# B -> A
.heat_half_b_to_a:
	push	%rbp
	mov	%rsp, %rbp

	mov	$1, %rdi
.Li_loop_b:
	cmp	%rbx, %rdi
	jg	.Li_done_b

	mov	$1, %rsi
.Lj_loop_b:
	cmp	%rbx, %rsi
	jg	.Lj_done_b

	mov	%rdi, %rax
	imul	%r10, %rax
	mov	%rsi, %rcx
	imul	%r14, %rcx
	add	%rax, %rcx
	lea	(%r12,%rcx,8), %r8	# B base
	lea	(%r13,%rcx,8), %r9	# A base

	mov	$1, %rdx
.Lk_loop_b:
	cmp	%rbx, %rdx
	jg	.Lk_done_b

	movsd	(%r8,%rdx,8), %xmm0	# center
	movapd	%xmm0, %xmm1

	# i-1
	mov	%r8, %rax
	sub	%r10, %rax
	movsd	(%rax,%rdx,8), %xmm2
	addsd	%xmm2, %xmm1

	# i+1
	mov	%r8, %rax
	add	%r10, %rax
	movsd	(%rax,%rdx,8), %xmm2
	addsd	%xmm2, %xmm1

	# j-1
	mov	%r8, %rax
	sub	%r14, %rax
	movsd	(%rax,%rdx,8), %xmm2
	addsd	%xmm2, %xmm1

	# j+1
	mov	%r8, %rax
	add	%r14, %rax
	movsd	(%rax,%rdx,8), %xmm2
	addsd	%xmm2, %xmm1

	# k-1
	lea	-8(%r8,%rdx,8), %rax
	movsd	(%rax), %xmm2
	addsd	%xmm2, %xmm1

	# k+1
	lea	8(%r8,%rdx,8), %rax
	movsd	(%rax), %xmm2
	addsd	%xmm2, %xmm1

	# 6*center = xmm2
	movapd	%xmm0, %xmm2
	addsd	%xmm2, %xmm2	# 2*center
	addsd	%xmm2, %xmm2	# 4*center
	addsd	%xmm0, %xmm2	# 5*center
	addsd	%xmm0, %xmm2	# 6*center
	subsd	%xmm2, %xmm1	# sum - 6*center

	mulsd	%xmm15, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r9,%rdx,8)

	inc	%rdx
	jmp	.Lk_loop_b
.Lk_done_b:
	inc	%rsi
	jmp	.Lj_loop_b
.Lj_done_b:
	inc	%rdi
	jmp	.Li_loop_b
.Li_done_b:
	leave
	ret

	.section .rodata
.LC0:
	.double 0.125

	.section .note.GNU-stack,"",@progbits
