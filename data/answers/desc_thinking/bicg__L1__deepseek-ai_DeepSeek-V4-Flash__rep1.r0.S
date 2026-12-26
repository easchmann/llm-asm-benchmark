	.globl bicg
	.text

# void bicg(long m, long n, const double *A, double *s, double *q, 
#           const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, rsp+8 = r

bicg:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r12		# m
	mov	%rsi, %r13		# n
	mov	%rdx, %r14		# A
	mov	%rcx, %r15		# s
	mov	%r8, %rbx		# q
	mov	%r9, %rcx		# p
	mov	16(%rbp), %r9		# r

	# Zero out s[0..m-1]
	xor	%eax, %eax
	xorpd	%xmm0, %xmm0
.Lzero_s:
	cmp	%r12, %rax
	jge	.Lzero_done
	movsd	%xmm0, (%r15,%rax,8)
	inc	%rax
	jmp	.Lzero_s
.Lzero_done:

	# Loop over rows i = 0 .. n-1
	xor	%r10, %r10		# i
.Lrow_loop:
	cmp	%r13, %r10
	jge	.Ldone

	# q[i] = sum_{j} A[i*m + j] * p[j]
	# Use vectorized dot product (AVX, 4 doubles per iteration)
	xorpd	%xmm1, %xmm1		# sum
	mov	%r12, %r11		# j counter
	dec	%r11
	js	.Lq_done

	# Precompute pointer to row start
	mov	%r10, %rax
	imul	%r12, %rax
	leaq	(%r14,%rax,8), %rsi	# row base

	xor	%eax, %eax		# j = 0
	
	# Handle 4 doubles at a time with AVX
.Lq_unroll:
	cmp	$4, %r11
	jl	.Lq_tail
	vmovupd	(%rsi,%rax,8), %ymm2
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	add	$4, %rax
	sub	$4, %r11
	jmp	.Lq_unroll

.Lq_tail:
	# scalar tail
	xor	%rdx, %rdx	# tail index
.Lq_tail_loop:
	cmp	%r11, %rdx
	jge	.Lq_finish
	movsd	(%rsi,%rax,8), %xmm2
	movsd	(%rcx,%rax,8), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1
	inc	%rax
	inc	%rdx
	jmp	.Lq_tail_loop

.Lq_finish:
	# horizontal add ymm1 to scalar
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1
	movsd	%xmm1, (%rbx,%r10,8)
	# Zero sum for next row
	xorpd	%xmm1, %xmm1
	jmp	.Lq_done

.Lq_done:

	# s[j] += r[i] * A[i][j]
	mov	(%r9,%r10,8), %xmm4	# r[i]
	# vectorized
	mov	%r10, %rax
	imul	%r12, %rax
	leaq	(%r14,%rax,8), %rsi	# row base
	xor	%rax, %rax		# j = 0
	mov	%r12, %r11
.Ls_unroll:
	cmp	$4, %r11
	jl	.Ls_tail
	vmovupd	(%rsi,%rax,8), %ymm2
	# replicate r[i] into all lanes
	vbroadcastsd	%xmm4, %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	(%r15,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r15,%rax,8)
	add	$4, %rax
	sub	$4, %r11
	jmp	.Ls_unroll

.Ls_tail:
	xor	%rdx, %rdx
.Ls_tail_loop:
	cmp	%r11, %rdx
	jge	.Ls_done
	movsd	(%rsi,%rax,8), %xmm2
	mulsd	%xmm4, %xmm2
	addsd	(%r15,%rax,8), %xmm2
	movsd	%xmm2, (%r15,%rax,8)
	inc	%rax
	inc	%rdx
	jmp	.Ls_tail_loop

.Ls_done:
	inc	%r10
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
