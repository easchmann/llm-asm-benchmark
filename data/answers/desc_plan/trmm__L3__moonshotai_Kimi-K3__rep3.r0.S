# trmm: B <- alpha * A^T * B, A unit lower triangular (m x m), B m x n, row-major.
#
# B_new(i,j) = alpha * ( B(i,j) + sum_{k=i+1..m-1} A(k,i) * B(k,j) )
#
# Rows are processed ascending (i = 0..m-1): row i reads only B rows i..m-1
# and writes only B row i, so the in-place update is safe.
#
# System V AMD64: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B.
# AVX1-only instructions (subset of the permitted SSE2/AVX/AVX2), no calls.

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# ymm15 = [alpha, alpha, alpha, alpha] (AVX1 register-only broadcast)
	vmovddup	%xmm0, %xmm14			# xmm14 = [alpha, alpha]
	vinsertf128	$1, %xmm14, %ymm14, %ymm15

	# Byte strides (the only multiplications: shifts by 3)
	leaq	(,%rdi,8), %r14				# r14 = 8*m  (A row stride)
	leaq	(,%rsi,8), %r15				# r15 = 8*n  (B row stride)

	# Running pointers / counts
	leaq	(%rdx,%r14), %r13			# r13 = &A(1,0) = &A(i+1,i) for i=0
	movq	%rcx, %r10				# r10 = &B(0,0) = &B(i,0)
	leaq	-1(%rdi), %rbp				# rbp = m-1-i  (k terms, row 0)
	xorl	%ebx, %ebx				# rbx = i = 0

.Lrow_loop:
	xorl	%eax, %eax				# rax = j = 0

# ---------------- 16-wide column blocks ----------------
.Lb16_test:
	movq	%rsi, %r11
	subq	%rax, %r11				# remaining = n - j
	cmpq	$16, %r11
	jl	.Lb16_end

	# accumulators = B(i, j..j+15)  (implicit unit diagonal: 1*B(i,:))
	vmovupd	(%r10,%rax,8), %ymm8
	vmovupd	32(%r10,%rax,8), %ymm9
	vmovupd	64(%r10,%rax,8), %ymm10
	vmovupd	96(%r10,%rax,8), %ymm11

	movq	%r13, %r8				# r8  = &A(i+1,i)
	leaq	(%r10,%r15), %r9			# r9  = &B(i+1,0)
	movq	%rbp, %r11				# r11 = m-1-i terms
	testq	%r11, %r11
	jz	.Lk16_done
.Lk16:							# k = i+1 .. m-1
	vbroadcastsd	(%r8), %ymm13			# ymm13 = A(k,i) x 4
	vmovupd	(%r9,%rax,8), %ymm0
	vmovupd	32(%r9,%rax,8), %ymm1
	vmovupd	64(%r9,%rax,8), %ymm2
	vmovupd	96(%r9,%rax,8), %ymm3
	vmulpd	%ymm13, %ymm0, %ymm0
	vmulpd	%ymm13, %ymm1, %ymm1
	vmulpd	%ymm13, %ymm2, %ymm2
	vmulpd	%ymm13, %ymm3, %ymm3
	vaddpd	%ymm0, %ymm8, %ymm8
	vaddpd	%ymm1, %ymm9, %ymm9
	vaddpd	%ymm2, %ymm10, %ymm10
	vaddpd	%ymm3, %ymm11, %ymm11
	addq	%r14, %r8				# next A row (k+1, i)
	addq	%r15, %r9				# next B row (k+1, :)
	decq	%r11
	jnz	.Lk16
.Lk16_done:
	vmulpd	%ymm15, %ymm8, %ymm8			# scale by alpha once
	vmulpd	%ymm15, %ymm9, %ymm9
	vmulpd	%ymm15, %ymm10, %ymm10
	vmulpd	%ymm15, %ymm11, %ymm11
	vmovupd	%ymm8, (%r10,%rax,8)
	vmovupd	%ymm9, 32(%r10,%rax,8)
	vmovupd	%ymm10, 64(%r10,%rax,8)
	vmovupd	%ymm11, 96(%r10,%rax,8)

	addq	$16, %rax
	jmp	.Lb16_test
.Lb16_end:

# ---------------- 4-wide column blocks ----------------
.Lb4_test:
	movq	%rsi, %r11
	subq	%rax, %r11
	cmpq	$4, %r11
	jl	.Lb4_end

	vmovupd	(%r10,%rax,8), %ymm8			# acc = B(i, j..j+3)

	movq	%r13, %r8
	leaq	(%r10,%r15), %r9
	movq	%rbp, %r11
	testq	%r11, %r11
	jz	.Lk4_done
.Lk4:
	vbroadcastsd	(%r8), %ymm13
	vmovupd	(%r9,%rax,8), %ymm0
	vmulpd	%ymm13, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm8, %ymm8
	addq	%r14, %r8
	addq	%r15, %r9
	decq	%r11
	jnz	.Lk4
.Lk4_done:
	vmulpd	%ymm15, %ymm8, %ymm8
	vmovupd	%ymm8, (%r10,%rax,8)

	addq	$4, %rax
	jmp	.Lb4_test
.Lb4_end:

# ---------------- scalar tail (n mod 4 columns) ----------------
.Lb1_test:
	cmpq	%rsi, %rax
	jge	.Lrow_next

	vmovsd	(%r10,%rax,8), %xmm8			# acc = B(i,j)

	movq	%r13, %r8
	leaq	(%r10,%r15), %r9
	movq	%rbp, %r11
	testq	%r11, %r11
	jz	.Lk1_done
.Lk1:
	vmovsd	(%r9,%rax,8), %xmm0			# B(k,j)
	vmulsd	(%r8), %xmm0, %xmm0			# * A(k,i)
	vaddsd	%xmm0, %xmm8, %xmm8
	addq	%r14, %r8
	addq	%r15, %r9
	decq	%r11
	jnz	.Lk1
.Lk1_done:
	vmulsd	%xmm15, %xmm8, %xmm8			# * alpha (low lane)
	vmovsd	%xmm8, (%r10,%rax,8)

	incq	%rax
	jmp	.Lb1_test

# ---------------- advance to next row ----------------
.Lrow_next:
	addq	%r15, %r10				# &B(i+1,0)
	addq	%r14, %r13
	addq	$8, %r13				# &A(i+2,i+1)
	decq	%rbp					# one fewer k term
	incq	%rbx
	cmpq	%rdi, %rbx
	jl	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%rbx
	popq	%rbp
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
