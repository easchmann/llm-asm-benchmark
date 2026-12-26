# bicg: q = A * p,  s = A^T * r   (A is n x m, row-major)
# GNU assembler, AT&T syntax, System V ABI, x86-64 Linux
# No calls, no AVX-512; uses AVX (256-bit) + scalar fallback.

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13

	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 40(%rsp) = r
	mov	%rdi, %rbx		# rbx = m
	mov	%rdx, %rbp		# rbp = A row base (advances by 8*m per row)
	mov	%r9,  %r13		# r13 = p
	mov	40(%rsp), %r12		# r12 = r

	mov	%rbx, %r11
	shl	$3, %r11		# r11 = 8*m (row byte stride / total byte count)
	mov	%rbx, %rax
	and	$-4, %rax		# rax = m & ~3
	mov	%rax, %r10
	shl	$3, %r10		# r10 = 8*(m & ~3) : vector body byte limit

	# ---- Phase A: zero s (m doubles at rcx) ----
	vxorpd	%xmm0, %xmm0, %ymm0	# ymm0 = 0
	xor	%rax, %rax
.Lzvec:
	cmp	%r10, %rax
	jae	.Lztail
	vmovupd	%ymm0, (%rcx,%rax)
	add	$32, %rax
	jmp	.Lzvec
.Lztail:
	# rax == r10 here; scalar tail of zeroing: elements m&~3 .. m-1
	cmp	%r11, %rax
	jae	.Lzdone
	vmovsd	%xmm0, (%rcx,%rax)
	add	$8, %rax
	jmp	.Lztail
.Lzdone:

	# ---- Outer loop over rows i = n-1 .. 0 ----
	# rsi still holds n
.Louter:
	dec	%rsi			# i = rsi
	js	.Ldone

	vbroadcastsd	(%r12,%rsi,8), %ymm4	# ymm4 = r[i] in all lanes
	vxorpd	%xmm2, %xmm2, %ymm2	# ymm2 = q accumulator (vector part)
	vxorpd	%xmm5, %xmm5, %xmm5	# xmm5 = q tail accumulator
	xor	%rdx, %rdx		# rdx = byte cursor within row / s / p

.Linner:
	cmp	%r10, %rdx
	jae	.Litail
	vmovupd	(%rbp,%rdx), %ymm0	# A row chunk
	vmovapd	%ymm0, %ymm1
	vmovupd	(%r13,%rdx), %ymm3	# p chunk
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm2	# q partial
	vmulpd	%ymm4, %ymm0, %ymm0	# A chunk * r[i]
	vmovupd	(%rcx,%rdx), %ymm1	# s chunk
	vaddpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx,%rdx)	# s accumulate
	add	$32, %rdx
	jmp	.Linner

.Litail:
	# scalar tail: j elements m&~3 .. m-1
	cmp	%r11, %rdx
	jae	.Lidone
	# s[j] += A[i][j] * r[i]
	vmovsd	(%rbp,%rdx), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0	# low lane of ymm4 == r[i]
	vmovsd	(%rcx,%rdx), %xmm1
	vaddsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rcx,%rdx)
	# q_acc += A[i][j] * p[j]
	vmovsd	(%rbp,%rdx), %xmm0
	vmulsd	(%r13,%rdx), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5
	add	$8, %rdx
	jmp	.Litail

.Lidone:
	# horizontal reduction of ymm2 -> low 64 bits of xmm6
	vextractf128	$1, %ymm2, %xmm6
	vaddpd	%xmm2, %xmm6, %xmm6
	vhaddpd	%xmm6, %xmm6, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm6	# add scalar tail partial
	vmovsd	%xmm6, (%r8,%rsi,8)	# q[i] = row dot product

	add	%r11, %rbp		# advance to next row of A
	jmp	.Louter

.Ldone:
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	bicg, .-bicg
