# gemver.S -- x86-64 implementation of gemver (GNU assembler, AT&T syntax)
#
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
#   A = A + u1*v1^T + u2*v2^T     (pass 1)
#   x = x + beta*A^T*y + z        (pass 2, row-wise accumulation into x)
#   w = w + alpha*A*x             (pass 3)
#
# System V AMD64:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   stack at entry: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z
#
# After 6 pushes (48 bytes) the stack args sit at 56/64/72/80(%rsp).

	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	56(%rsp), %rbx		# rbx = w
	mov	64(%rsp), %r12		# r12 = x
	mov	72(%rsp), %r13		# r13 = y
	mov	80(%rsp), %r14		# r14 = z
	mov	%rdi, %r15
	shl	$3, %r15		# r15 = 8*n (row stride of A in bytes)
	mov	%rdi, %rbp
	and	$-4, %rbp		# rbp = n & ~3 (vector bound, multiple of 4)

# ---------------------------------------------------------------------------
# Pass 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   rax = i, r10 = &A[i][0], r11 = j
# ---------------------------------------------------------------------------
	xor	%eax, %eax
	mov	%rsi, %r10
.Lp1_outer:
	cmp	%rdi, %rax
	jge	.Lp1_done
	vbroadcastsd (%rdx,%rax,8), %ymm2	# u1[i] in all lanes
	vbroadcastsd (%r8,%rax,8), %ymm3	# u2[i] in all lanes
	xor	%r11d, %r11d
.Lp1_vec:
	cmp	%rbp, %r11
	jge	.Lp1_tail
	vmovupd	(%r10,%r11,8), %ymm4		# A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm5		# v1[j..j+3]
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	(%r9,%r11,8), %ymm5		# v2[j..j+3]
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r10,%r11,8)
	add	$4, %r11
	jmp	.Lp1_vec
.Lp1_tail:
	cmp	%rdi, %r11
	jge	.Lp1_row_done
	vmovsd	(%r10,%r11,8), %xmm4
	vmovsd	(%rcx,%r11,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5		# u1[i]*v1[j]
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%r9,%r11,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5		# u2[i]*v2[j]
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r10,%r11,8)
	inc	%r11
	jmp	.Lp1_tail
.Lp1_row_done:
	add	%r15, %r10
	inc	%rax
	jmp	.Lp1_outer
.Lp1_done:

# ---------------------------------------------------------------------------
# Pass 2a: x[j] += z[j]
# ---------------------------------------------------------------------------
	xor	%r11d, %r11d
.Lp2a_vec:
	cmp	%rbp, %r11
	jge	.Lp2a_tail
	vmovupd	(%r12,%r11,8), %ymm4
	vaddpd	(%r14,%r11,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r12,%r11,8)
	add	$4, %r11
	jmp	.Lp2a_vec
.Lp2a_tail:
	cmp	%rdi, %r11
	jge	.Lp2a_done
	vmovsd	(%r12,%r11,8), %xmm4
	vaddsd	(%r14,%r11,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r12,%r11,8)
	inc	%r11
	jmp	.Lp2a_tail
.Lp2a_done:

# ---------------------------------------------------------------------------
# Pass 2b: x[j] += beta * sum_i A[i][j]*y[i]
#   iterate rows i, s = beta*y[i], x[*] += s * A[i][*]
#   rax = i, r10 = &A[i][0], r11 = j
# ---------------------------------------------------------------------------
	xor	%eax, %eax
	mov	%rsi, %r10
.Lp2b_outer:
	cmp	%rdi, %rax
	jge	.Lp2b_done
	vmovsd	(%r13,%rax,8), %xmm8		# y[i]
	vmulsd	%xmm1, %xmm8, %xmm8		# s = beta*y[i]
	vbroadcastsd %xmm8, %ymm8		# s in all lanes (AVX2)
	xor	%r11d, %r11d
.Lp2b_vec:
	cmp	%rbp, %r11
	jge	.Lp2b_tail
	vmovupd	(%r12,%r11,8), %ymm4		# x[j..j+3]
	vmovupd	(%r10,%r11,8), %ymm5		# A[i][j..j+3]
	vmulpd	%ymm8, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r12,%r11,8)
	add	$4, %r11
	jmp	.Lp2b_vec
.Lp2b_tail:
	cmp	%rdi, %r11
	jge	.Lp2b_row_done
	vmovsd	(%r12,%r11,8), %xmm4
	vmovsd	(%r10,%r11,8), %xmm5
	vmulsd	%xmm8, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r12,%r11,8)
	inc	%r11
	jmp	.Lp2b_tail
.Lp2b_row_done:
	add	%r15, %r10
	inc	%rax
	jmp	.Lp2b_outer
.Lp2b_done:

# ---------------------------------------------------------------------------
# Pass 3: w[i] += alpha * dot(A[i][*], x[*])
#   rax = i, r10 = &A[i][0], r11 = j, ymm9 = accumulator
# ---------------------------------------------------------------------------
	xor	%eax, %eax
	mov	%rsi, %r10
.Lp3_outer:
	cmp	%rdi, %rax
	jge	.Lp3_done
	vxorpd	%ymm9, %ymm9, %ymm9
	xor	%r11d, %r11d
.Lp3_vec:
	cmp	%rbp, %r11
	jge	.Lp3_reduce
	vmovupd	(%r10,%r11,8), %ymm4		# A[i][j..j+3]
	vmulpd	(%r12,%r11,8), %ymm4, %ymm4	# * x[j..j+3]
	vaddpd	%ymm4, %ymm9, %ymm9
	add	$4, %r11
	jmp	.Lp3_vec
.Lp3_reduce:
	vextractf128 $1, %ymm9, %xmm4
	vaddpd	%xmm4, %xmm9, %xmm9		# fold lanes 2,3 into 0,1
	vunpckhpd %xmm9, %xmm9, %xmm4
	vaddsd	%xmm4, %xmm9, %xmm9		# total in low lane of xmm9
.Lp3_tail:
	cmp	%rdi, %r11
	jge	.Lp3_store
	vmovsd	(%r10,%r11,8), %xmm4
	vmulsd	(%r12,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm9, %xmm9
	inc	%r11
	jmp	.Lp3_tail
.Lp3_store:
	vmulsd	%xmm0, %xmm9, %xmm9		# alpha * dot
	vaddsd	(%rbx,%rax,8), %xmm9, %xmm9	# + w[i]
	vmovsd	%xmm9, (%rbx,%rax,8)
	add	%r15, %r10
	inc	%rax
	jmp	.Lp3_outer
.Lp3_done:

# ---------------------------------------------------------------------------
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	gemver, .-gemver

	.section .note.GNU-stack,"",@progbits
