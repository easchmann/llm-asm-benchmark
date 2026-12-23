	.text
	.globl	atax
	.type	atax, @function
atax:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r8          # m
	mov	%rsi, %r9          # n
	mov	%rdx, %r10         # A
	mov	%rcx, %r11         # x
	mov	%r8, %rbx          # y
	mov	%r9, %r12          # tmp

	xor	%rax, %rax         # i = 0

.Lrow_loop:
	# compute row index i in rax
	mov	%rax, %r13         # i

	# zero accumulating ymm register
	vpxor	%ymm15, %ymm15, %ymm15

	# set ymm14 to all zero in every lane
	vpxor	%ymm14, %ymm14, %ymm14

	# rdi = &A[i*n]
	mov	%r13, %rdi
	imul	%r9, %rdi
	lea	(%r10, %rdi, 8), %rdi

	mov	%r9, %rsi          # remaining n
	xor	%ecx, %ecx         # offset (8-byte units)

.Lrow_inner:
	cmp	$4, %rsi
	jb	.Lrow_tail

	vmovupd	(%rdi, %rcx, 8), %ymm0
	vmovupd	(%r11, %rcx, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm15, %ymm1, %ymm15

	add	$4, %rcx
	sub	$4, %rsi
	jmp	.Lrow_inner

.Lrow_tail:
	test	%rsi, %rsi
	jz	.Lrow_done

	# handle remaining 1–3 elements with scalar FMA-free operations
	xor	%edx, %edx
.Lrow_tail_loop:
	movsd	(%rdi, %rcx, 8), %xmm0
	mulsd	(%r11, %rcx, 8), %xmm0
	addsd	%xmm0, %xmm15
	inc	%rcx
	dec	%rsi
	jnz	.Lrow_tail_loop

.Lrow_done:
	# horizontally sum lanes of ymm15
	vextractf128	$1, %ymm15, %xmm1
	vaddpd	%xmm1, %xmm15, %xmm15
	vhaddpd	%xmm15, %xmm15, %xmm15     # xmm15[0] = sum

	movsd	%xmm15, (%r12, %r13, 8)     # tmp[i] = sum

	# zero out y[0..n-1]
	# do once outside loop to avoid redundant work
	# We'll do it after the tmp loop instead.

	inc	%r13
	mov	%r13, %rax
	mov	%r13, %rdi
	cmp	%r8, %r13
	jl	.Lrow_loop

	# zero y[0..n-1]
	mov	%r9, %rax
	xor	%edx, %edx
.Lzero_y:
	vmovupd	%ymm14, (%rbx, %rdx, 8)
	add	$4, %rdx
	cmp	%rax, %rdx
	jb	.Lzero_y_padded
	# if rdx >= n, done unless n not multiple of 4
	jmp	.Lzero_y_check

.Lzero_y_padded:
	jmp	.Lzero_y

.Lzero_y_check:
	# ensure full zero (in case n not multiple of 4)
	# safer: just zero remainder scalar
	# actually if n<4 the above may not run; handle:
	# We'll do a tail zero based on rax vs rdx

	# Recompute: rdx is count processed so far (multiple of 4)
	# need to zero up to n
	mov	%r9, %rax
	cmp	%rax, %rdx
	jae	.Lzero_y_done

.Lzero_y_tail:
	pxor	%xmm0, %xmm0
	movsd	%xmm0, (%rbx, %rdx, 8)
	inc	%rdx
	cmp	%rax, %rdx
	jb	.Lzero_y_tail

.Lzero_y_done:

	# Second pass: y += sum_i tmp[i] * A[i*n + j]
	xor	%r13, %r13          # i = 0

.Lcol_outer:
	# scalar? Use SIMD over j
	mov	%r8, %rdi
	cmp	%rdi, %r13
	jae	.Ldone

	mov	%r13, %rdi
	imul	%r9, %rdi
	lea	(%r10, %rdi, 8), %rdi   # A[i*n]

	vmovddup	(%r12, %r13, 8), %ymm0  # broadcast tmp[i]

	xor	%ecx, %ecx

.Lcol_inner:
	cmp	$4, %r9
	jb	.Lcol_tail
	mov	%r9, %rsi
	sub	%rcx, %rsi
	cmp	$4, %rsi
	jb	.Lcol_tail

	vmovupd	(%rdi, %rcx, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rbx, %rcx, 8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx, %rcx, 8)

	add	$4, %rcx
	jmp	.Lcol_inner

.Lcol_tail:
	cmp	%r9, %rcx
	jae	.Lcol_next

	mov	%r9, %rsi
	sub	%rcx, %rsi

.Lcol_tail_loop:
	movsd	(%rdi, %rcx, 8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%rbx, %rcx, 8), %xmm1
	movsd	%xmm1, (%rbx, %rcx, 8)
	inc	%rcx
	dec	%rsi
	jnz	.Lcol_tail_loop

.Lcol_next:
	inc	%r13
	jmp	.Lcol_outer

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	vzeroupper
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
