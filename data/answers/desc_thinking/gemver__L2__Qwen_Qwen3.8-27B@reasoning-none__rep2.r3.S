	.text
	.globl gemver
	.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
#
# System V AMD64 calling convention:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   [rsp+8]  = w
#   [rsp+16] = x
#   [rsp+24] = y
#   [rsp+32] = z

gemver:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%r10
	push	%r11
	sub	$32, %rsp
	# Now stack has 8+8+32 = 48 bytes of saved regs + 32 = 80 from rbp
	# But let's be careful. rbp points to saved rbp.
	# After push rbp: [rbp] = old rbp
	# After mov rsp,rbp: rbp = rsp
	# After push rbx: [rbp-8] = rbx, rsp = rbp-8
	# ... 6 more pushes: r12,r13,r14,r15,r10,r11
	# So rbp-8=rbx, rbp-16=r12, rbp-24=r13, rbp-32=r14, rbp-40=r15, rbp-48=r10, rbp-56=r11
	# After sub $32, rsp: rsp = rbp-56-32 = rbp-88
	#
	# The arguments on stack (at function entry):
	# [rsp_entry+8] = w
	# [rsp_entry+16] = x
	# [rsp_entry+24] = y
	# [rsp_entry+32] = z
	#
	# At function entry, rsp_entry = rbp (after push rbp and mov rsp,rbp)
	# Wait no. Let me re-think.
	#
	# On entry:
	#   rsp points to the return address? No, in System V, after the call,
	#   the first 6 args are in registers, the rest on stack.
	#   The stack has: [rsp]=w, [rsp+8]=x, [rsp+16]=y, [rsp+24]=z
	#
	# We do: push rbp; mov rsp, rbp
	#   Now [rbp] = old rbp, rsp = rbp
	#   The args are now at: [rbp+8]=w, [rbp+16]=x, [rbp+24]=y, [rbp+32]=z
	#
	# Then push rbx, r12, r13, r14, r15, r10, r11 (7 pushes)
	#   [rbp-8] = rbx
	#   [rbp-16] = r12
	#   [rbp-24] = r13
	#   [rbp-32] = r14
	#   [rbp-40] = r15
	#   [rbp-48] = r10
	#   [rbp-56] = r11
	#   rsp = rbp-56
	#
	# Then sub $32, rsp: rsp = rbp-88
	#
	# So to access the original stack args:
	#   w  at [rbp+8]
	#   x  at [rbp+16]
	#   y  at [rbp+24]
	#   z  at [rbp+32]

	mov	%rdi, %r12       # r12 = n
	mov	%rsi, %r13       # r13 = A
	mov	%rdx, %r14       # r14 = u1
	mov	%rcx, %r15       # r15 = v1
	mov	%r8, %r10        # r10 = u2
	mov	%r9, %r11        # r11 = v2
	mov	8(%rbp), %rbx     # rbx = w
	mov	16(%rbp), %rcx    # rcx = x
	mov	24(%rbp), %rdx    # rdx = y
	mov	32(%rbp), %rsi    # rsi = z

	# xmm0 = alpha, xmm1 = beta (already in these from calling convention)

	# STEP 1: A = A + u1*v1^T + u2*v2^T
	# For each row i (0-indexed), add u1[i]*v1[j] + u2[i]*v2[j] to A[i*n+j]
	mov	%r12, %rax
	dec	%rax
.Ls1_i:
	test	%rax, %rax
	jl	.Ls1_end
	# i = rax
	mov	%rax, %r9
	shl	$3, %r9
	movsd	(%r14,%r9), %xmm2   # xmm2 = u1[i]
	mov	%rax, %r9
	shl	$3, %r9
	movsd	(%r10,%r9), %xmm3   # xmm3 = u2[i]
	mov	%rax, %r9
	imul	%r12, %r9
	shl	$3, %r9
	lea	(%r13,%r9), %r9       # r9 = pointer to row i of A
	mov	%r12, %rdx
	dec	%rdx
.Ls1_j:
	test	%rdx, %rdx
	jl	.Ls1_jend
	# j = rdx
	mov	%rdx, %r11
	shl	$3, %r11
	movsd	(%r15,%r11), %xmm4   # xmm4 = v1[j]
	mov	%rdx, %r11
	shl	$3, %r11
	movsd	(%r10,%r11), %xmm5   # xmm5 = v2[j]
	mulsd	%xmm2, %xmm4        # xmm4 = u1[i]*v1[j]
	mulsd	%xmm3, %xmm5        # xmm5 = u2[i]*v2[j]
	addsd	%xmm5, %xmm4        # xmm4 = u1[i]*v1[j] + u2[i]*v2[j]
	mov	%rdx, %r11
	shl	$3, %r11
	addsd	(%r9,%r11), %xmm4    # xmm4 += A[i*n+j]
	movsd	%xmm4, (%r9,%r11)   # A[i*n+j] = xmm4
	dec	%rdx
	jmp	.Ls1_j
.Ls1_jend:
	dec	%rax
	jmp	.Ls1_i
.Ls1_end:

	# STEP 2: x = x + beta*A^T*y + z
	# For each i (0-indexed), x[i] = x[i] + beta * sum_j A[j*n+i] * y[j] + z[i]
	mov	%r12, %rax
	dec	%rax
.Ls2_i:
	test	%rax, %rax
	jl	.Ls2_end
	# i = rax
	pxor	%xmm4, %xmm4
	mov	%r12, %rdx
	dec	%rdx
.Ls2_j:
	test	%rdx, %rdx
	jl	.Ls2_jend
	# j = rdx
	mov	%rdx, %r9
	imul	%r12, %r9
	add	%rax, %r9
	shl	$3, %r9
	mov	%rdx, %r11
	shl	$3, %r11
	movsd	(%r13,%r9), %xmm5   # xmm5 = A[j*n+i]
	mulsd	(%rdx,%r11), %xmm5   # xmm5 *= y[j]
	addsd	%xmm5, %xmm4        # xmm4 += A[j*n+i]*y[j]
	dec	%rdx
	jmp	.Ls2_j
.Ls2_jend:
	mov	%rax, %r9
	shl	$3, %r9
	mulsd	%xmm1, %xmm4        # xmm4 *= beta
	movsd	(%rsi,%r9), %xmm5   # xmm5 = z[i]
	addsd	%xmm5, %xmm4        # xmm4 += z[i]
	movsd	(%rcx,%r9), %xmm5   # xmm5 = x[i]
	addsd	%xmm5, %xmm4        # xmm4 += x[i]
	movsd	%xmm4, (%rcx,%r9)   # x[i] = xmm4
	dec	%rax
	jmp	.Ls2_i
.Ls2_end:

	# STEP 3: w = w + alpha*A*x
	# For each i (0-indexed), w[i] = w[i] + alpha * sum_j A[i*n+j] * x[j]
	mov	%r12, %rax
	dec	%rax
.Ls3_i:
	test	%rax, %rax
	jl	.Ls3_end
	# i = rax
	mov	%rax, %r9
	imul	%r12, %r9
	shl	$3, %r9
	lea	(%r13,%r9), %r9       # r9 = pointer to row i of A
	pxor	%xmm4, %xmm4
	mov	%r12, %rdx
	dec	%rdx
.Ls3_j:
	test	%rdx, %rdx
	jl	.Ls3_jend
	# j = rdx
	mov	%rdx, %r11
	shl	$3, %r11
	movsd	(%r9,%r11), %xmm5    # xmm5 = A[i*n+j]
	mulsd	(%rcx,%r11), %xmm5   # xmm5 *= x[j]
	addsd	%xmm5, %xmm4        # xmm4 += A[i*n+j]*x[j]
	dec	%rdx
	jmp	.Ls3_j
.Ls3_jend:
	mov	%rax, %r9
	shl	$3, %r9
	mulsd	%xmm0, %xmm4        # xmm4 *= alpha
	movsd	(%rbx,%r9), %xmm5   # xmm5 = w[i]
	addsd	%xmm5, %xmm4        # xmm4 += w[i]
	movsd	%xmm4, (%rbx,%r9)   # w[i] = xmm4
	dec	%rax
	jmp	.Ls3_i
.Ls3_end:

	add	$32, %rsp
	pop	%r11
	pop	%r10
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size gemver, .-gemver
