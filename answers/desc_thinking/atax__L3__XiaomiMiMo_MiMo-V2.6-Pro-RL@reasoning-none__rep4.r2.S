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

	xor	%r10, %r10         # i = 0

.L1_outer:
	mov	%r10, %rdi
	imul	%r14, %rdi
	lea	(%r13, %rdi, 8), %rsi  # &A[i*n]

	# Initialize accumulator variables using regular registers
	# r8d-free: rbx, r12-r15, r11 in use
	# Use ransom registers (rax, rcx for counters, rdi for tmp)
	# Use ymm4 as main acc, ymm5 as secondary acc for 2x unroll
	
	vpxor	%ymm4, %ymm4, %ymm4   # acc0 = 0
	vpxor	%ymm5, %ymm5, %ymm5   # acc1 = 0

	xor	%rax, %rax              # j = 0
	mov	%r14, %rcx              # remaining = n

.L1_vec:
	cmp	$8, %rcx
	jb	.L1_vec4_check

	# Process 8 elements (2 ymm registers)
	vmovupd	(%rsi, %rax, 8), %ymm1
	vmovupd	(%r12, %rax, 8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm4, %ymm1, %ymm4

	vmovupd	32(%rsi, %rax, 8), %ymm1
	vmovupd	32(%r12, %rax, 8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm5, %ymm1, %ymm5

	add	$8, %rax
	sub	$8, %rcx
	jmp	.L1_vec

.L1_vec4_check:
	cmp	$4, %rcx
	jb	.L1_tail

	vmovupd	(%rsi, %rax, 8), %ymm1
	vmovupd	(%r12, %rax, 8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm4, %ymm1, %ymm4

	add	$4, %rax
	sub	$4, %rcx

.L1_tail:
# ---- scalar tail handling using xmm6 as accumulate ----
	vpxor	%xmm6, %xmm6, %xmm6
	test	%rcx, %rcx
	jz	.L1_reduce

.L1_tail_loop:
	vmovsd	(%rsi, %rax, 8), %xmm1
	vmulsd	(%r12, %rax, 8), %xmm1, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm6
	inc	%rax
	dec	%rcx
	jnz	.L1_tail_loop

.L1_reduce:
	# Combine acc0 (ymm4) and acc1 (ymm5) and tail (xmm6)
	vaddpd	%ymm4, %ymm5, %ymm4
	vextractf128	$1, %ymm4, %xmm1
	vaddpd	%xmm1, %xmm4, %xmm4    # xmm4: a0+a2, a1+a3
	vhaddpd	%xmm4, %xmm4, %xmm4    # xmm4[0] = sum
	vaddsd	%xmm6, %xmm4, %xmm4    # add tail

	vmovsd	%xmm4, (%r11, %r10, 8) # tmp[i]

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
	vpxor	%xmm0, %xmm0, %xmm0
.Lzero_tail_loop:
	vmovsd	%xmm0, (%rbx, %rax, 8)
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

	vbroadcastsd	(%r11, %r10, 8), %ymm0  # broadcast tmp[i]

	xor	%rax, %rax             # j = 0
	mov	%r14, %rcx             # remaining = n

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
	vmovsd	(%rsi, %rax, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rbx, %rax, 8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx, %rax, 8)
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
