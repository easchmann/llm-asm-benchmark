	.globl heat3d
	.text

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B

heat3d:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp

	mov	%rdi, %r12		# tsteps
	mov	%rsi, %r13		# n
	mov	%rdx, %r14		# A
	mov	%rcx, %r15		# B

	# if tsteps==0 or n<3 -> return
	cmp	$0, %r12
	je	.done
	cmp	$3, %r13
	jl	.done

	# precompute n*n and n*n*n
	mov	%r13, %rax
	imul	%r13, %rax
	mov	%rax, %r11		# r11 = n*n
	imul	%r13, %rax
	mov	%rax, %r10		# r10 = n*n*n (total elements)

	# loop over tsteps
	mov	$0, %rbx		# t counter
.Ltstep:
	cmp	%r12, %rbx
	jge	.done

	# --- A -> B pass ---
	# For each interior i,j,k
	mov	$1, %rcx		# i
.Li_AB:
	cmp	%r13, %rcx
	jge	.Li_done_AB
	mov	$1, %rdx		# j
.Lj_AB:
	cmp	%r13, %rdx
	jge	.Lj_done_AB
	mov	$1, %rsi		# k
.Lk_AB:
	cmp	%r13, %rsi
	jge	.Lk_done_AB

	# compute index = (i*n + j)*n + k
	mov	%rcx, %rax		# i
	imul	%r13, %rax
	add	%rdx, %rax		# i*n + j
	imul	%r13, %rax
	add	%rsi, %rax		# +k

	# load A values
	mov	%rax, %r8
	shl	$3, %r8
	mov	%r14, %r9
	add	%r8, %r9		# ptrA_mid

	# (i-1,j,k)
	mov	%rax, %r8
	sub	%r11, %r8		# index - n*n
	shl	$3, %r8
	mov	%r14, %r10
	add	%r8, %r10		# ptrA_up
	movsd	(%r10), %xmm0

	# (i+1,j,k)
	mov	%rax, %r8
	add	%r11, %r8		# index + n*n
	shl	$3, %r8
	mov	%r14, %r10
	add	%r8, %r10		# ptrA_down
	addsd	(%r10), %xmm0

	# (i,j-1,k)
	mov	%rax, %r8
	sub	%r13, %r8		# index - n
	shl	$3, %r8
	mov	%r14, %r10
	add	%r8, %r10		# ptrA_left
	addsd	(%r10), %xmm0

	# (i,j+1,k)
	mov	%rax, %r8
	add	%r13, %r8		# index + n
	shl	$3, %r8
	mov	%r14, %r10
	add	%r8, %r10		# ptrA_right
	addsd	(%r10), %xmm0

	# (i,j,k-1)
	mov	%rax, %r8
	sub	$1, %r8
	shl	$3, %r8
	mov	%r14, %r10
	add	%r8, %r10		# ptrA_front
	addsd	(%r10), %xmm0

	# (i,j,k+1)
	mov	%rax, %r8
	add	$1, %r8
	shl	$3, %r8
	mov	%r14, %r10
	add	%r8, %r10		# ptrA_back
	addsd	(%r10), %xmm0

	# sum of 6 neighbours in xmm0
	# Now compute B = 0.125*sum - 0.25*A + A
	# = 0.125*sum + 0.75*A  (since -0.25*A + A = 0.75*A)
	mulsd	.LC0125(%rip), %xmm0
	movsd	(%r9), %xmm1		# A_mid
	mulsd	.LC075(%rip), %xmm1
	addsd	%xmm1, %xmm0

	# store to B
	mov	%rax, %r8
	shl	$3, %r8
	mov	%r15, %r10
	add	%r8, %r10
	movsd	%xmm0, (%r10)

	inc	%rsi
	jmp	.Lk_AB
.Lk_done_AB:
	inc	%rdx
	jmp	.Lj_AB
.Lj_done_AB:
	inc	%rcx
	jmp	.Li_AB
.Li_done_AB:

	# --- B -> A pass ---
	mov	$1, %rcx		# i
.Li_BA:
	cmp	%r13, %rcx
	jge	.Li_done_BA
	mov	$1, %rdx		# j
.Lj_BA:
	cmp	%r13, %rdx
	jge	.Lj_done_BA
	mov	$1, %rsi		# k
.Lk_BA:
	cmp	%r13, %rsi
	jge	.Lk_done_BA

	# compute index = (i*n + j)*n + k
	mov	%rcx, %rax		# i
	imul	%r13, %rax
	add	%rdx, %rax		# i*n + j
	imul	%r13, %rax
	add	%rsi, %rax		# +k

	# load B values
	mov	%rax, %r8
	shl	$3, %r8
	mov	%r15, %r9
	add	%r8, %r9		# ptrB_mid

	# (i-1,j,k)
	mov	%rax, %r8
	sub	%r11, %r8
	shl	$3, %r8
	mov	%r15, %r10
	add	%r8, %r10		# ptrB_up
	movsd	(%r10), %xmm0

	# (i+1,j,k)
	mov	%rax, %r8
	add	%r11, %r8
	shl	$3, %r8
	mov	%r15, %r10
	add	%r8, %r10		# ptrB_down
	addsd	(%r10), %xmm0

	# (i,j-1,k)
	mov	%rax, %r8
	sub	%r13, %r8
	shl	$3, %r8
	mov	%r15, %r10
	add	%r8, %r10		# ptrB_left
	addsd	(%r10), %xmm0

	# (i,j+1,k)
	mov	%rax, %r8
	add	%r13, %r8
	shl	$3, %r8
	mov	%r15, %r10
	add	%r8, %r10		# ptrB_right
	addsd	(%r10), %xmm0

	# (i,j,k-1)
	mov	%rax, %r8
	sub	$1, %r8
	shl	$3, %r8
	mov	%r15, %r10
	add	%r8, %r10		# ptrB_front
	addsd	(%r10), %xmm0

	# (i,j,k+1)
	mov	%rax, %r8
	add	$1, %r8
	shl	$3, %r8
	mov	%r15, %r10
	add	%r8, %r10		# ptrB_back
	addsd	(%r10), %xmm0

	# sum of 6 neighbours in xmm0
	mulsd	.LC0125(%rip), %xmm0
	movsd	(%r9), %xmm1		# B_mid
	mulsd	.LC075(%rip), %xmm1
	addsd	%xmm1, %xmm0

	# store to A
	mov	%rax, %r8
	shl	$3, %r8
	mov	%r14, %r10
	add	%r8, %r10
	movsd	%xmm0, (%r10)

	inc	%rsi
	jmp	.Lk_BA
.Lk_done_BA:
	inc	%rdx
	jmp	.Lj_BA
.Lj_done_BA:
	inc	%rcx
	jmp	.Li_BA
.Li_done_BA:

	inc	%rbx
	jmp	.Ltstep

.done:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.section .rodata
.LC0125:	.double 0.125
.LC075:		.double 0.75
