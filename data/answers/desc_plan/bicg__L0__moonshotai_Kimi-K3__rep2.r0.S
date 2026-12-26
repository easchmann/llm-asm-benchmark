	.text
	.globl	bicg
	.type	bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r=[rsp+8]
bicg:
	mov	8(%rsp), %rax		# 7th argument: r (loaded before any push)
	push	%rbx
	push	%r12
	push	%r13
	lea	(,%rdi,8), %r12		# r12 = row stride in bytes = 8*m
	mov	%rdi, %r13
	and	$-4, %r13		# r13 = m4 = m & ~3 (vector part length)
	mov	%rdx, %rbx		# rbx = pointer to current row A[i*m]

	# ---- Phase 1: for (i = 0; i < m; i++) s[i] = 0.0 ----
	vxorpd	%ymm0, %ymm0, %ymm0	# zero value
	xor	%r11, %r11		# j = 0
.Lzvec:
	cmp	%r13, %r11
	jge	.Lztail
	vmovupd	%ymm0, (%rcx,%r11,8)	# s[j..j+3] = 0
	add	$4, %r11
	jmp	.Lzvec
.Lztail:
	cmp	%rdi, %r11
	jge	.Lzdone
	vmovsd	%xmm0, (%rcx,%r11,8)	# s[j] = 0
	inc	%r11
	jmp	.Lztail
.Lzdone:

	# ---- Phase 2: outer loop over i = 0 .. n-1 ----
	xor	%r10, %r10		# i = 0
.Louter:
	cmp	%rsi, %r10
	jge	.Lepi
	vbroadcastsd	(%rax,%r10,8), %ymm4	# ymm4 = r[i] in all 4 lanes
	vxorpd	%ymm5, %ymm5, %ymm5	# vector q accumulator
	vxorpd	%xmm6, %xmm6, %xmm6	# scalar q accumulator (tail)
	xor	%r11, %r11		# j = 0

	# inner vector loop: j < m4, step 4
.Lvec:
	cmp	%r13, %r11
	jge	.Ltail
	vmovupd	(%rbx,%r11,8), %ymm0	# A[i*m + j .. +3]
	vmovupd	(%r9,%r11,8), %ymm1	# p[j..j+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# A * p
	vaddpd	%ymm1, %ymm5, %ymm5	# q partial sums
	vmovupd	(%rcx,%r11,8), %ymm3	# s[j..j+3]
	vmulpd	%ymm0, %ymm4, %ymm2	# r[i] * A
	vaddpd	%ymm2, %ymm3, %ymm3	# s + r[i]*A
	vmovupd	%ymm3, (%rcx,%r11,8)	# store s[j..j+3]
	add	$4, %r11
	jmp	.Lvec

	# inner scalar tail: j < m, step 1 (0..3 iterations)
.Ltail:
	cmp	%rdi, %r11
	jge	.Lreduce
	vmovsd	(%rbx,%r11,8), %xmm0	# A[i*m + j]
	vmovsd	(%r9,%r11,8), %xmm1	# p[j]
	vmulsd	%xmm0, %xmm1, %xmm1	# A * p
	vaddsd	%xmm1, %xmm6, %xmm6	# q scalar accumulator
	vmovsd	(%rcx,%r11,8), %xmm3	# s[j]
	vmulsd	%xmm0, %xmm4, %xmm2	# r[i] * A (xmm4 low lane = r[i])
	vaddsd	%xmm2, %xmm3, %xmm3	# s + r[i]*A
	vmovsd	%xmm3, (%rcx,%r11,8)	# store s[j]
	inc	%r11
	jmp	.Ltail

	# reduce ymm5 (+xmm6) and store q[i]
.Lreduce:
	vextractf128	$1, %ymm5, %xmm7	# high 128 bits
	vaddpd	%xmm7, %xmm5, %xmm5		# fold to 128 bits
	vunpckhpd	%xmm5, %xmm5, %xmm7	# xmm7 low = xmm5 high
	vaddsd	%xmm7, %xmm5, %xmm5		# scalar sum of vector lanes
	vaddsd	%xmm6, %xmm5, %xmm5		# add scalar tail sum
	vmovsd	%xmm5, (%r8,%r10,8)		# q[i] = result

	add	%r12, %rbx		# advance to next row of A
	inc	%r10
	jmp	.Louter

.Lepi:
	pop	%r13
	pop	%r12
	pop	%rbx
	vzeroupper
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
