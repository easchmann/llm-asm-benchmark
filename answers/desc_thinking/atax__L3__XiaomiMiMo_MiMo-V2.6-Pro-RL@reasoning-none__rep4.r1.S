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

	# Save arguments: m=rdi, n=rsi, A=rdx, x=rcx, y=r8, tmp=r9
	mov	%rdi, %r15         # m
	mov	%rsi, %r14         # n
	mov	%rdx, %r13         # A
	mov	%rcx, %r12         # x
	mov	%r8,  %rbx         # y
	mov	%r9,  %r11         # tmp

# ---------------- PASS 1: tmp[i] = sum_j A[i,j] * x[j] ----------------
	xor	%r10, %r10         # i = 0

.L1_outer:
	mov	%r10, %rdi
	imul	%r14, %rdi
	lea	(%r13, %rdi, 8), %rsi  # &A[i*n]

	vpxor	%ymm0, %ymm0, %ymm0   # acc

	xor	%rax, %rax              # j = 0
	mov	%r14, %rcx              # remaining = n

.L1_vec:
	cmp	$4, %rcx
	jb	.L1_tail

	vmovupd	(%rsi, %rax, 8), %ymm1
	vmovupd	(%r12, %rax, 8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	add	$4, %rax
	sub	$4, %rcx
	jmp	.L1_vec

.L1_tail:
	test	%rcx, %rcx
	jz	.L1_reduce

.L1_tail_loop:
	movsd	(%rsi, %rax, 8), %xmm1
	mulsd	(%r12, %rax, 8), %xmm1
	addsd	%xmm1, %xmm0
	inc	%rax
	dec	%rcx
	jnz	.L1_tail_loop

.L1_reduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0    # xmm0: a0+a2, a1+a3
	vhaddpd	%xmm0, %xmm0, %xmm0    # xmm0[0] = sum

	movsd	%xmm0, (%r11, %r10, 8) # tmp[i]

	inc	%r10
	cmp	%r15, %r10
	jb	.L1_outer

# ---------------- PASS 2: y[j] = sum_i A[i,j] * tmp[i] ----------------
	# Zero y[0..n-1]
	xor	%rax, %rax
	mov	%r14, %rcx
.Lzero_vec:
	cmp	$4, %rcx
	jb	.Lzero_tail
	vpxor	%ymm0, %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx, %rax, 8)
	add	$4, %rax
	sub	$4, %rcx
	jmp	.Lzero_vec

.Lzero_tail:
	test	%rcx, %rcx
	jz	.Lzero_done
	pxor	%xmm0, %xmm0
.Lzero_tail_loop:
	movsd	%xmm0, (%rbx, %rax, 8)
	inc	%rax
	dec	%rcx
	jnz	.Lzero_tail_loop
.Lzero_done:

	# Main loop over i
	xor	%r10, %r10             # i = 0

.L2_outer:
	mov	%r10, %rdi
	imul	%r14, %rdi
	lea	(%r13, %rdi, 8), %rsi  # &A[i*n]

	vmovddup	(%r11, %r10, 8), %ymm0  # broadcast tmp[i]

	xor	%rax, %rax             # j = 0
	mov	%r14, %rcx            # remaining = n

.L2_vec:
	cmp	$4, %rcx
	jb	.L2_tail

	vmovupd	(%rsi, %rax, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rbx, %rax, 8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx, %rax, 8)

	add	$4, %rax
	sub	$4, %rcx
	jmp	.L2_vec

.L2_tail:
	test	%rcx, %rcx
	jz	.L2_next

.L2_tail_loop:
	movsd	(%rsi, %rax, 8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%rbx, %rax, 8), %xmm1
	movsd	%xmm1, (%rbx, %rax, 8)
	inc	%rax
	dec	%rcx
	jnz	.L2_tail_loop

.L2_next:
	inc	%r10
	cmp	%r15, %r10
	jb	.L2_outer

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
