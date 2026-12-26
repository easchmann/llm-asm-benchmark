# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Computes s = A^T r, q = A p.  A is n x m row-major.
# GNU assembler, AT&T syntax, System V ABI, no AVX-512.

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	push	%rbx			# rbx (callee-saved) holds the row stride

	mov	16(%rsp), %r10		# 7th argument r (at 8(%rsp) before push)

	mov	%rdi, %rbx
	shl	$3, %rbx		# rbx = 8*m (row stride in bytes)

	mov	%rdi, %r11
	and	$-4, %r11		# r11 = m & -4

	# ---------------- clear s (output, initially undefined) ----------------
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%rax, %rax
.Lclear_vec:
	cmp	%r11, %rax
	jae	.Lclear_tail
	vmovupd	%ymm0, (%rcx,%rax,8)
	add	$4, %rax
	jmp	.Lclear_vec
.Lclear_tail:
	cmp	%rdi, %rax
	jae	.Lclear_done
	vmovsd	%xmm0, (%rcx,%rax,8)
	inc	%rax
	jmp	.Lclear_tail
.Lclear_done:

	# ---------------- loop over the n rows ----------------
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator for dot product (q[i])
	vbroadcastsd (%r10), %ymm3	# ymm3 = r[i] broadcast

	xor	%rax, %rax
.Lvec:
	cmp	%r11, %rax		# vector body: 4 columns per iteration
	jae	.Lreduce
	vmovupd	(%rdx,%rax,8), %ymm0	# ymm0 = A[i][j..j+3]
	vmulpd	(%r9,%rax,8), %ymm0, %ymm4	# ymm4 = A * p[j..j+3]
	vaddpd	%ymm4, %ymm2, %ymm2	# acc += ymm4
	vmulpd	%ymm3, %ymm0, %ymm5	# ymm5 = A * r[i]
	vaddpd	(%rcx,%rax,8), %ymm5, %ymm5	# + s[j..j+3]
	vmovupd	%ymm5, (%rcx,%rax,8)	# s[j..j+3] = ...
	add	$4, %rax
	jmp	.Lvec

.Lreduce:
	vextractf128 $1, %ymm2, %xmm4		# xmm4 = (x2, x3)
	vaddpd	%xmm2, %xmm4, %xmm4		# xmm4 = (x0+x2, x1+x3)
	vshufpd	$1, %xmm4, %xmm4, %xmm5		# xmm5 = (x1+x3, x1+x3)
	vaddsd	%xmm5, %xmm4, %xmm0		# xmm0 = total sum

.Lscal:
	cmp	%rdi, %rax		# scalar tail: while j < m
	jae	.Lstore_q
	vmovsd	(%rdx,%rax,8), %xmm1	# A[i][j]
	vmulsd	%xmm3, %xmm1, %xmm5	# A[i][j] * r[i]
	vmulsd	(%r9,%rax,8), %xmm1, %xmm4	# A[i][j] * p[j]
	vaddsd	%xmm4, %xmm0, %xmm0	# sum += A*p
	vaddsd	(%rcx,%rax,8), %xmm5, %xmm5	# s[j] + A*r[i]
	vmovsd	%xmm5, (%rcx,%rax,8)	# s[j] = ...
	inc	%rax
	jmp	.Lscal

.Lstore_q:
	vmovsd	%xmm0, (%r8)		# q[i] = sum

	add	%rbx, %rdx		# A row pointer += 8*m
	add	$8, %r10		# r++
	add	$8, %r8			# q++
	dec	%rsi			# --n
	jnz	.Lrow

	vzeroupper
	pop	%rbx
	ret
	.size	bicg, .-bicg
