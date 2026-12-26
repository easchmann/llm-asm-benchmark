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

	# Save args
	mov	%rdi, %r15		# tsteps
	mov	%rsi, %r14		# n
	mov	%rdx, %r13		# A
	mov	%rcx, %r12		# B

	# Compute n-2, n-1, n, n^2 constants
	lea	-2(%r14), %rbx		# rb x = n-2 (loop bound)
	lea	-1(%r14), %r11		# n-1

	# We'll use r10 = n*n (number of elements per layer)
	imul	%r14, %r14, %r10	# n*n

	# Prepare constants 0.125 in xmm15
	movsd	.LC0(%rip), %xmm15

	# Main tsteps loop
	mov	%r15, %rax
	test	%rax, %rax
	jz	.done

.tstep_loop:
	# ---------- A -> B (first half-step) ----------
	call	.heat_half_a_to_b
	# ---------- B -> A (second half-step) ----------
	call	.heat_half_b_to_a

	dec	%rax
	jnz	.tstep_loop
	jmp	.done

# ------------------------------------------------
# A -> B : B(i,j,k) = A(i,j,k) + 0.125*(A(i-1,j,k)+A(i+1,j,k)
#         + A(i,j-1,k)+A(i,j+1,k)+A(i,j,k-1)+A(i,j,k+1) - 6*A(i,j,k))
# ------------------------------------------------
.heat_half_a_to_b:
	push	%rbp
	mov	%rsp, %rbp

	# rbx = n-2 loop bound, r14=n, r10=n^2, r13=A, r12=B

	# Loop over i = 1 .. n-2
	xor	%edi, %edi
	# we'll increment rdi from 1..rbx for i
	mov	$1, %rdi
.Li_loop_a:
	cmp	%rbx, %rdi
	jg	.Li_done_a

	# Loop over j = 1 .. n-2
	mov	$1, %rsi
.Lj_loop_a:
	cmp	%rbx, %rsi
	jg	.Lj_done_a

	# pointer for A at (i,j,0): i*n^2 + j*n
	mov	%rdi, %rax
	imul	%r10, %rax		# i*n^2
	mov	%rsi, %rcx
	imul	%r14, %rcx		# j*n
	add	%rax, %rcx		# + base offset
	lea	(%r13,%rcx,8), %r8	# A_ij0 base pointer

	# same for B
	lea	(%r12,%rcx,8), %r9	# B_ij0 base

	# Loop over k = 1 .. n-2
	mov	$1, %rdx
.Lk_loop_a:
	cmp	%rbx, %rdx
	jg	.Lk_done_a

	# compute index = (i*n + j)*n + k
	# already have base, add k
	# Load A[i][j][k]
	movsd	(%r8,%rdx,8), %xmm0	# center
	movsd	%xmm0, %xmm1		# copy

	# neighbors:
	# A[i-1][j][k] : base - n^2 + k
	# A[i+1][j][k] : base + n^2 + k
	# A[i][j-1][k] : base - n   + k
	# A[i][j+1][k] : base + n   + k
	# A[i][j][k-1] : base + k-1
	# A[i][j][k+1] : base + k+1

	# i-1
	movsd	-0(%r8,%rdx,8), %xmm2	# placeholder, will override method
	mov	%r8, %rax
	sub	%r10, %rax		# base - n^2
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
	movsd	(%r8,%rdx,8-8), %xmm2
	addsd	%xmm2, %xmm1

	# k+1
	movsd	(%r8,%rdx,8+8), %xmm2
	addsd	%xmm2, %xmm1

	# now compute: xmm1 = sum of 6 neighbors - 6*center
	# center is still in xmm0
	movapd	%xmm0, %xmm2
	addsd	%xmm2, %xmm2	# 2*center
	addsd	%xmm2, %xmm2	# 4*center
	addsd	%xmm0, %xmm2	# 5*center
	addsd	%xmm0, %xmm2	# 6*center
	subsd	%xmm2, %xmm1	# sum - 6*center

	# multiply by 0.125
	mulsd	%xmm15, %xmm1

	# add center
	addsd	%xmm0, %xmm1

	# store to B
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

# ------------------------------------------------
# B -> A (same computation but swapped pointers)
# ------------------------------------------------
.heat_half_b_to_a:
	push	%rbp
	mov	%rsp, %rbp

	# Same loops but swap A and B roles: read from B, write to A
	xor	%edi, %edi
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
	lea	(%r12,%rcx,8), %r8	# B pointer
	lea	(%r13,%rcx,8), %r9	# A pointer

	mov	$1, %rdx
.Lk_loop_b:
	cmp	%rbx, %rdx
	jg	.Lk_done_b

	movsd	(%r8,%rdx,8), %xmm0
	movapd	%xmm0, %xmm1

	# same neighbor logic but from B
	mov	%r8, %rax
	sub	%r10, %rax
	movsd	(%rax,%rdx,8), %xmm2
	addsd	%xmm2, %xmm1

	mov	%r8, %rax
	add	%r10, %rax
	movsd	(%rax,%rdx,8), %xmm2
	addsd	%xmm2, %xmm1

	mov	%r8, %rax
	sub	%r14, %rax
	movsd	(%rax,%rdx,8), %xmm2
	addsd	%xmm2, %xmm1

	mov	%r8, %rax
	add	%r14, %rax
	movsd	(%rax,%rdx,8), %xmm2
	addsd	%xmm2, %xmm1

	movsd	(%r8,%rdx,8-8), %xmm2
	addsd	%xmm2, %xmm1

	movsd	(%r8,%rdx,8+8), %xmm2
	addsd	%xmm2, %xmm1

	movapd	%xmm0, %xmm2
	addsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm2
	addsd	%xmm0, %xmm2
	addsd	%xmm0, %xmm2
	subsd	%xmm2, %xmm1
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

.done:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	leave
	ret

	.section .rodata
.LC0:
	.double 0.125

	.size heat3d, .-heat3d
	.section .note.GNU-stack,"",@progbits
