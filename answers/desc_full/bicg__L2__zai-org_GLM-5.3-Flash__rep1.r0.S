# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:  s = A^T r   (s[j] = sum_i A[i*m + j] * r[i])
#            q = A p     (q[i] = sum_j A[i*m + j] * p[j])
#
# Strategy: single pass over the rows of A.  For each row i:
#   - accumulate s[j] += A[i][j] * r[i]   (with r[i] broadcast)
#   - accumulate the dot product q[i] = sum_j A[i][j] * p[j]
# Uses AVX: 4 doubles per ymm iteration, scalar cleanup for remainders.

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Load arguments per SysV ABI:
	#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+56] = r
	mov	%rdi, %rbx              # rbx = m
	mov	%rdx, %r12              # r12 = A base
	mov	%rcx, %r13              # r13 = s base
	mov	%r8,  %r14              # r14 = q base
	mov	%r9,  %r15              # r15 = p base
	mov	56(%rsp), %rbp          # rbp = r

	mov	%rbx, %r8
	shl	$3, %r8                 # r8 = m * 8 (row stride)

	# ---- Zero s (m doubles) ----
	mov	%r13, %rax
	vxorpd	%xmm0, %xmm0, %xmm0
	mov	%rbx, %rcx
.Lzvec:
	cmp	$4, %rcx
	jb	.Lztail
	vmovupd	%ymm0, (%rax)
	add	$32, %rax
	sub	$4, %rcx
	jmp	.Lzvec
.Lztail:
	test	%rcx, %rcx
	jz	.Lzdone
	vmovsd	%xmm0, (%rax)
	add	$8, %rax
	dec	%rcx
	jmp	.Lztail
.Lzdone:

	# ---- Main loop over rows: rsi = row counter (n down to 0) ----
.Louter:
	mov	%r12, %rax              # rax = current A row pointer
	mov	%r15, %r10              # r10 = current p pointer
	mov	%r13, %r11              # r11 = current s pointer
	lea	(%rax,%r8,1), %r9       # r9 = end of row
	vxorpd	%ymm0, %ymm0, %ymm0     # q accumulator (vector part)
	vxorpd	%xmm7, %xmm7, %xmm7     # q accumulator (scalar tail part)
	vbroadcastsd	(%rbp), %ymm1   # ymm1 = broadcast r[i]
	add	$8, %rbp

.Lvecloop:
	mov	%rax, %rdx
	add	$32, %rdx
	cmp	%r9, %rdx
	ja	.Ltail                  # fewer than 4 doubles left
	vmovupd	(%rax), %ymm2           # a[0..3]
	vmovupd	(%r10), %ymm3           # p[0..3]
	vmovupd	(%r11), %ymm4           # s[0..3]
	vmulpd	%ymm1, %ymm2, %ymm5     # a * r[i]
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11)           # s += a * r[i]
	vmulpd	%ymm3, %ymm2, %ymm6     # a * p
	vaddpd	%ymm6, %ymm0, %ymm0     # q acc += a * p
	add	$32, %rax
	add	$32, %r10
	add	$32, %r11
	jmp	.Lvecloop

.Ltail:
	cmp	%r9, %rax
	jae	.Ldonerow
	vmovsd	(%rax), %xmm2           # a[j]
	vmovsd	(%r10), %xmm3           # p[j]
	mulsd	%xmm2, %xmm3            # a[j] * p[j]
	addsd	%xmm3, %xmm7            # scalar q acc
	vmovsd	(%r11), %xmm4           # s[j]
	mulsd	%xmm1, %xmm2            # a[j] * r[i]
	addsd	%xmm2, %xmm4
	vmovsd	%xmm4, (%r11)           # s[j] += a[j] * r[i]
	add	$8, %rax
	add	$8, %r10
	add	$8, %r11
	jmp	.Ltail

.Ldonerow:
	# horizontal sum of ymm0 into xmm2
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm0, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm7, %xmm2, %xmm2     # add scalar tail
	vmovsd	%xmm2, (%r14)           # q[i] = result
	add	$8, %r14

	add	%r8, %r12               # advance A to next row
	dec	%rsi
	jnz	.Louter

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	bicg, .-bicg
