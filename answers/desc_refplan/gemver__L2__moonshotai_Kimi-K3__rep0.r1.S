# gemver: A = A + u1 v1^T + u2 v2^T; x = x + beta A^T y + z; w = w + alpha A x
# System V AMD64, GNU as, AT&T syntax, AVX/AVX2 (256-bit, unaligned).
#
#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   xmm0 = alpha, xmm1 = beta
#   stack args: w, x, y, z -> after 5 pushes: 48/56/64/72(%rsp)
#
# Fix vs. previous version: all column loops ran their body once before
# checking the bound (do-while).  With n < 4 the vector loop still executed
# (r15 = 0) and with n % 4 == 0 the scalar tail still executed, both storing
# past the end of A / x and polluting the dot product for w.  Every loop is
# now entered through its bound test (while-style).

	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	48(%rsp), %r10		# r10 = w
	mov	56(%rsp), %r11		# r11 = x
	mov	64(%rsp), %rbx		# rbx = y
	mov	72(%rsp), %r12		# r12 = z

	mov	%rdi, %r15
	and	$-4, %r15		# r15 = n & -4 (multiple-of-4 bound)

# ---------------- Step 1: A = A + u1 v1^T + u2 v2^T ----------------
	mov	%rsi, %r13		# r13 = &A[i][0]
	xor	%r14, %r14		# i = 0
.Ls1_row:
	vbroadcastsd (%rdx,%r14,8), %ymm3	# u1[i]
	vbroadcastsd (%r8,%r14,8), %ymm4	# u2[i]
	xor	%rax, %rax		# j = 0
	jmp	.Ls1_vtest
.Ls1_vloop:				# columns j..j+3
	vmovupd	(%rcx,%rax,8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5		# u1[i]*v1[j..]
	vaddpd	(%r13,%rax,8), %ymm5, %ymm5	# A + u1 v1
	vmovupd	(%r9,%rax,8), %ymm6
	vmulpd	%ymm4, %ymm6, %ymm6		# u2[i]*v2[j..]
	vaddpd	%ymm6, %ymm5, %ymm5		# (A + u1 v1) + u2 v2
	vmovupd	%ymm5, (%r13,%rax,8)
	add	$4, %rax
.Ls1_vtest:
	cmp	%r15, %rax
	jb	.Ls1_vloop
.Ls1_stest:				# scalar tail (may be empty)
	cmp	%rdi, %rax
	jnb	.Ls1_next
.Ls1_sloop:
	vmovsd	(%rcx,%rax,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vaddsd	(%r13,%rax,8), %xmm5, %xmm5
	vmovsd	(%r9,%rax,8), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%r13,%rax,8)
	add	$1, %rax
	cmp	%rdi, %rax
	jb	.Ls1_sloop
.Ls1_next:
	lea	(%r13,%rdi,8), %r13	# next row of A
	add	$1, %r14
	cmp	%rdi, %r14
	jb	.Ls1_row

# ---------------- Step 2: x = x + beta * A^T * y ----------------
	mov	%rsi, %r13		# r13 = &A[r][0] (updated A)
	vbroadcastsd %xmm1, %ymm2	# beta in all lanes
	xor	%r14, %r14		# r = 0
.Ls2_row:
	vbroadcastsd (%rbx,%r14,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4	# t = beta*y[r] (all lanes)
	xor	%rax, %rax		# c = 0
	jmp	.Ls2_vtest
.Ls2_vloop:				# x[c..c+3] += t*A[r][c..c+3]
	vmovupd	(%r13,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	(%r11,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%r11,%rax,8)
	add	$4, %rax
.Ls2_vtest:
	cmp	%r15, %rax
	jb	.Ls2_vloop
.Ls2_stest:				# scalar tail (may be empty)
	cmp	%rdi, %rax
	jnb	.Ls2_next
.Ls2_sloop:
	vmovsd	(%r13,%rax,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	(%r11,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%r11,%rax,8)
	add	$1, %rax
	cmp	%rdi, %rax
	jb	.Ls2_sloop
.Ls2_next:
	lea	(%r13,%rdi,8), %r13	# next row of A
	add	$1, %r14
	cmp	%rdi, %r14
	jb	.Ls2_row

# ---------------- Step 3: x = x + z ----------------
	xor	%rax, %rax
	jmp	.Ls3_vtest
.Ls3_vloop:
	vmovupd	(%r12,%rax,8), %ymm5
	vaddpd	(%r11,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%r11,%rax,8)
	add	$4, %rax
.Ls3_vtest:
	cmp	%r15, %rax
	jb	.Ls3_vloop
.Ls3_stest:				# scalar tail (may be empty)
	cmp	%rdi, %rax
	jnb	.Ls3_done
.Ls3_sloop:
	vmovsd	(%r12,%rax,8), %xmm5
	vaddsd	(%r11,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%r11,%rax,8)
	add	$1, %rax
	cmp	%rdi, %rax
	jb	.Ls3_sloop
.Ls3_done:

# ---------------- Step 4: w = w + alpha * A * x ----------------
	mov	%rsi, %r13		# r13 = &A[i][0]
	xor	%r14, %r14		# i = 0
.Ls4_row:
	vxorpd	%ymm4, %ymm4, %ymm4	# dot-product accumulator
	xor	%rax, %rax		# j = 0
	jmp	.Ls4_vtest
.Ls4_vloop:
	vmovupd	(%r13,%rax,8), %ymm5
	vmulpd	(%r11,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	add	$4, %rax
.Ls4_vtest:
	cmp	%r15, %rax
	jb	.Ls4_vloop
	# horizontal sum of ymm4 -> low lane of xmm4
	vextractf128 $1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	vunpckhpd %xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
.Ls4_stest:				# scalar tail (may be empty)
	cmp	%rdi, %rax
	jnb	.Ls4_scale
.Ls4_sloop:
	vmovsd	(%r13,%rax,8), %xmm5
	vmulsd	(%r11,%rax,8), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	add	$1, %rax
	cmp	%rdi, %rax
	jb	.Ls4_sloop
.Ls4_scale:
	vmulsd	%xmm0, %xmm4, %xmm4	# alpha * d
	vaddsd	(%r10,%r14,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r10,%r14,8)	# w[i] += alpha * d
	lea	(%r13,%rdi,8), %r13	# next row of A
	add	$1, %r14
	cmp	%rdi, %r14
	jb	.Ls4_row

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
