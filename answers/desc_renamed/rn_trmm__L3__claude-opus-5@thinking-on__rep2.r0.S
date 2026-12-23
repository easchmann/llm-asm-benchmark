	.text
	.globl	tri_left_apply
	.type	tri_left_apply, @function

# void tri_left_apply(double *X, long cols, const double *L,
#                     double factor, long dim)
#   rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim
#
#   X[i,j] <- factor * ( X[i,j] + sum_{k>i} L[k,i]*X[k,j] )
#   processed with i ascending, which is safe in place.

tri_left_apply:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rcx, %r9
	shl	$3, %r9			# r9  = stride   = dim*8
	lea	(%r9,%r9), %r13		# r13 = 2*stride
	lea	(%r13,%r9), %r14	# r14 = 3*stride
	lea	(%r13,%r13), %r15	# r15 = 4*stride
	lea	8(%r9), %rbp		# rbp = (dim+1)*8  (L column step)

	test	%rcx, %rcx
	jle	.Ldone
	test	%rsi, %rsi
	jle	.Ldone

# ---------------------------------------------------------------- 4 columns
.Lblock4:
	cmp	$4, %rsi
	jl	.Lsingle

	xor	%r8, %r8		# i = 0
	lea	8(%rdx), %rbx		# &L[1,0]  (= L + (i*dim+i+1) for i=0)

.Li4:
	mov	%rbx, %r10		# pL = &L[i+1,i]
	lea	8(%rdi,%r8,8), %r11	# pX = &X[i+1,j]
	mov	%rcx, %r12
	sub	%r8, %r12
	dec	%r12			# n = dim-1-i

	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vxorpd	%xmm6, %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7

	mov	%r12, %rax
	shr	$2, %rax		# number of 4-wide chunks
	jz	.Lred4
.Lk4:
	vmovupd	(%r10), %ymm15		# L[k..k+3, i]
	vmovupd	(%r11), %ymm8
	vmulpd	%ymm15, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4
	vmovupd	(%r11,%r9), %ymm9
	vmulpd	%ymm15, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm5, %ymm5
	vmovupd	(%r11,%r13), %ymm10
	vmulpd	%ymm15, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm6, %ymm6
	vmovupd	(%r11,%r14), %ymm11
	vmulpd	%ymm15, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm7, %ymm7
	add	$32, %r10
	add	$32, %r11
	dec	%rax
	jnz	.Lk4

.Lred4:
	vextractf128 $1, %ymm4, %xmm8
	vaddpd	%xmm8, %xmm4, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4
	vextractf128 $1, %ymm5, %xmm9
	vaddpd	%xmm9, %xmm5, %xmm5
	vhaddpd	%xmm5, %xmm5, %xmm5
	vextractf128 $1, %ymm6, %xmm10
	vaddpd	%xmm10, %xmm6, %xmm6
	vhaddpd	%xmm6, %xmm6, %xmm6
	vextractf128 $1, %ymm7, %xmm11
	vaddpd	%xmm11, %xmm7, %xmm7
	vhaddpd	%xmm7, %xmm7, %xmm7

	and	$3, %r12		# leftover 0..3 elements
	jz	.Lsto4
.Lt4:
	vmovsd	(%r10), %xmm15
	vmovsd	(%r11), %xmm8
	vmulsd	%xmm15, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm4, %xmm4
	vmovsd	(%r11,%r9), %xmm9
	vmulsd	%xmm15, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm5, %xmm5
	vmovsd	(%r11,%r13), %xmm10
	vmulsd	%xmm15, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm6, %xmm6
	vmovsd	(%r11,%r14), %xmm11
	vmulsd	%xmm15, %xmm11, %xmm11
	vaddsd	%xmm11, %xmm7, %xmm7
	add	$8, %r10
	add	$8, %r11
	dec	%r12
	jnz	.Lt4

.Lsto4:
	lea	(%rdi,%r8,8), %rax	# &X[i,j]
	vaddsd	(%rax), %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax)
	vaddsd	(%rax,%r9), %xmm5, %xmm5
	vmulsd	%xmm0, %xmm5, %xmm5
	vmovsd	%xmm5, (%rax,%r9)
	vaddsd	(%rax,%r13), %xmm6, %xmm6
	vmulsd	%xmm0, %xmm6, %xmm6
	vmovsd	%xmm6, (%rax,%r13)
	vaddsd	(%rax,%r14), %xmm7, %xmm7
	vmulsd	%xmm0, %xmm7, %xmm7
	vmovsd	%xmm7, (%rax,%r14)

	add	%rbp, %rbx		# next L column (i*dim+i+1 advances by dim+1)
	inc	%r8
	cmp	%rcx, %r8
	jl	.Li4

	add	%r15, %rdi		# X += 4 columns
	sub	$4, %rsi
	jmp	.Lblock4

# ---------------------------------------------------------------- 1 column
.Lsingle:
	test	%rsi, %rsi
	jle	.Ldone
.Lcol1:
	xor	%r8, %r8		# i = 0
	lea	8(%rdx), %rbx
.Li1:
	mov	%rbx, %r10
	lea	8(%rdi,%r8,8), %r11
	mov	%rcx, %r12
	sub	%r8, %r12
	dec	%r12			# n = dim-1-i

	vxorpd	%xmm4, %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5

	mov	%r12, %rax
	shr	$3, %rax		# 8-element chunks
	jz	.Lk1b
.Lk1a:
	vmovupd	(%r10), %ymm8
	vmulpd	(%r11), %ymm8, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4
	vmovupd	32(%r10), %ymm9
	vmulpd	32(%r11), %ymm9, %ymm9
	vaddpd	%ymm9, %ymm5, %ymm5
	add	$64, %r10
	add	$64, %r11
	dec	%rax
	jnz	.Lk1a
.Lk1b:
	vaddpd	%ymm5, %ymm4, %ymm4
	and	$7, %r12
	mov	%r12, %rax
	shr	$2, %rax
	jz	.Lred1
	vmovupd	(%r10), %ymm8
	vmulpd	(%r11), %ymm8, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4
	add	$32, %r10
	add	$32, %r11
.Lred1:
	vextractf128 $1, %ymm4, %xmm8
	vaddpd	%xmm8, %xmm4, %xmm4
	vhaddpd	%xmm4, %xmm4, %xmm4

	and	$3, %r12
	jz	.Lsto1
.Lt1:
	vmovsd	(%r10), %xmm8
	vmulsd	(%r11), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm4, %xmm4
	add	$8, %r10
	add	$8, %r11
	dec	%r12
	jnz	.Lt1
.Lsto1:
	lea	(%rdi,%r8,8), %rax
	vaddsd	(%rax), %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax)

	add	%rbp, %rbx
	inc	%r8
	cmp	%rcx, %r8
	jl	.Li1

	add	%r9, %rdi		# next column
	dec	%rsi
	jnz	.Lcol1

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	tri_left_apply, .-tri_left_apply

	.section	.note.GNU-stack,"",@progbits
