# gemver: A = A + u1 v1^T + u2 v2^T; x = x + beta A^T y + z; w = w + alpha A x
# System V AMD64, GNU as, AT&T syntax, AVX/AVX2 (256-bit, unaligned).
#
#   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   xmm0 = alpha, xmm1 = beta
#   stack args: w, x, y, z (loaded after 5 pushes: 48/56/64/72(%rsp))

	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	48(%rsp), %r10		# w
	mov	56(%rsp), %r11		# x
	mov	64(%rsp), %rbx		# y
	mov	72(%rsp), %r12		# z

	mov	%rdi, %r15
	and	$-4, %r15		# r15 = n & -4 (vector-loop bound)

# ---------- Step 1: A = A + u1 v1^T + u2 v2^T ----------
	mov	%rsi, %r13		# r13 = &A[i][0]
	xor	%r14, %r14		# i = 0
1:
	vbroadcastsd (%rdx,%r14,8), %ymm3	# u1[i]
	vbroadcastsd (%r8,%r14,8), %ymm4	# u2[i]
	xor	%rax, %rax		# j = 0
2:					# vector: 4 columns at a time
	vmovupd	(%rcx,%rax,8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5	# u1[i]*v1[j..j+3]
	vaddpd	(%r13,%rax,8), %ymm5, %ymm5	# A + u1 v1
	vmovupd	(%r9,%rax,8), %ymm6
	vmulpd	%ymm4, %ymm6, %ymm6	# u2[i]*v2[j..j+3]
	vaddpd	%ymm6, %ymm5, %ymm5	# (A + u1 v1) + u2 v2
	vmovupd	%ymm5, (%r13,%rax,8)
	add	$4, %rax
	cmp	%r15, %rax
	jb	2b
3:					# scalar tail
	vmovsd	(%rcx,%rax,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vaddsd	(%r13,%rax,8), %xmm5, %xmm5
	vmovsd	(%r9,%rax,8), %xmm6
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%r13,%rax,8)
	add	$1, %rax
	cmp	%rdi, %rax
	jb	3b
	lea	(%r13,%rdi,8), %r13	# next row of A
	add	$1, %r14
	cmp	%rdi, %r14
	jb	1b

# ---------- Step 2: x = x + beta * A^T * y ----------
	mov	%rsi, %r13		# r13 = &A[r][0]
	vbroadcastsd %xmm1, %ymm2	# beta
	xor	%r14, %r14		# r = 0
4:
	vbroadcastsd (%rbx,%r14,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4	# t = beta*y[r] (all lanes, incl. xmm4)
	xor	%rax, %rax		# c = 0
5:					# x[c..c+3] += t * A[r][c..c+3]
	vmovupd	(%r13,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	(%r11,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%r11,%rax,8)
	add	$4, %rax
	cmp	%r15, %rax
	jb	5b
6:					# scalar tail
	vmovsd	(%r13,%rax,8), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	(%r11,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%r11,%rax,8)
	add	$1, %rax
	cmp	%rdi, %rax
	jb	6b
	lea	(%r13,%rdi,8), %r13	# next row of A
	add	$1, %r14
	cmp	%rdi, %r14
	jb	4b

# ---------- Step 3: x = x + z ----------
	xor	%rax, %rax
7:
	vmovupd	(%r12,%rax,8), %ymm5
	vaddpd	(%r11,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%r11,%rax,8)
	add	$4, %rax
	cmp	%r15, %rax
	jb	7b
8:
	vmovsd	(%r12,%rax,8), %xmm5
	vaddsd	(%r11,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, (%r11,%rax,8)
	add	$1, %rax
	cmp	%rdi, %rax
	jb	8b

# ---------- Step 4: w = w + alpha * A * x ----------
	mov	%rsi, %r13		# r13 = &A[i][0]
	xor	%r14, %r14		# i = 0
9:
	vxorpd	%ymm4, %ymm4, %ymm4	# dot-product accumulator
	xor	%rax, %rax
10:
	vmovupd	(%r13,%rax,8), %ymm5
	vmulpd	(%r11,%rax,8), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	add	$4, %rax
	cmp	%r15, %rax
	jb	10b
	# horizontal sum of ymm4 -> xmm4
	vextractf128 $1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	vunpckhpd %xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
11:					# scalar tail of the dot product
	vmovsd	(%r13,%rax,8), %xmm5
	vmulsd	(%r11,%rax,8), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	add	$1, %rax
	cmp	%rdi, %rax
	jb	11b
	vmulsd	%xmm0, %xmm4, %xmm4	# alpha * d
	vaddsd	(%r10,%r14,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r10,%r14,8)	# w[i] += alpha * d
	lea	(%r13,%rdi,8), %r13	# next row of A
	add	$1, %r14
	cmp	%rdi, %r14
	jb	9b

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
