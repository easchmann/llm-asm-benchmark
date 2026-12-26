# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# Computes:  tmp = A * x        (phase 1: one row-wise dot product per i)
#            y   = A^T * tmp    (phase 2: row-wise AXPY updates into y)
#
# System V AMD64:  rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Register use:
#   rbx = B16 = (8n) & ~127   bytes covered by 16-double unrolled blocks
#   r12 = B4  = (8n) & ~31    bytes covered by complete 4-double vectors
#   r13 = running row pointer into A (advances by one row per outer iter)
#   r11 = 8n (row stride in bytes)
#   rax = outer index i        r10 = inner byte offset
#   ymm0-ymm3 = accumulators / working blocks
#   ymm4,ymm5 = load temporaries     ymm6 = broadcast tmp[i]
#   xmm7      = scalar-tail accumulator (phase 1)
#
# AVX (256-bit) with unaligned loads/stores only; no calls made.

	.text
	.globl	atax
	.type	atax, @function
atax:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	leaq	(,%rsi,8), %r11		# r11 = 8*n (row stride / row length in bytes)
	movq	%r11, %r12
	andq	$-32, %r12		# r12 = B4  = 8*(n & ~3)
	movq	%r11, %rbx
	andq	$-128, %rbx		# rbx = B16 = 8*(n & ~15)

# ------------------------------------------------------------------ phase 1
# tmp[i] = dot(A[i][:], x)

	movq	%rdx, %r13		# r13 = &A[0][0]
	xorl	%eax, %eax		# i = 0

.Lp1_outer:
	cmpq	%rdi, %rax
	jge	.Lp1_done

	vxorpd	%ymm0, %ymm0, %ymm0	# four independent accumulators
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%xmm7, %xmm7, %xmm7	# scalar-tail accumulator
	xorl	%r10d, %r10d		# byte offset = 0

.Lp1_main:				# 16 doubles = 128 bytes per iteration
	cmpq	%rbx, %r10
	jge	.Lp1_vtail

	vmovupd	(%r13,%r10), %ymm4
	vmulpd	(%rcx,%r10), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%r13,%r10), %ymm5
	vmulpd	32(%rcx,%r10), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%r13,%r10), %ymm4
	vmulpd	64(%rcx,%r10), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%r13,%r10), %ymm5
	vmulpd	96(%rcx,%r10), %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$128, %r10
	jmp	.Lp1_main

.Lp1_vtail:				# 4 doubles per iteration (0-3 times)
	cmpq	%r12, %r10
	jge	.Lp1_stail

	vmovupd	(%r13,%r10), %ymm4
	vmulpd	(%rcx,%r10), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$32, %r10
	jmp	.Lp1_vtail

.Lp1_stail:				# scalar remainder (n & 3 times)
	cmpq	%r11, %r10
	jge	.Lp1_reduce

	vmovsd	(%r13,%r10), %xmm4
	vmulsd	(%rcx,%r10), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm7, %xmm7

	addq	$8, %r10
	jmp	.Lp1_stail

.Lp1_reduce:				# tree reduction of ymm0..ymm3 + xmm7
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%rax,8)	# tmp[i] = sum

	addq	%r11, %r13		# advance one row of A
	incq	%rax
	jmp	.Lp1_outer
.Lp1_done:

# ------------------------------------------------------------------ phase 2a
# y[j] = A[0][j] * tmp[0]   (store-only: y's initial contents are undefined)

	movq	%rdx, %r13		# r13 = row 0 of A
	vbroadcastsd (%r9), %ymm6	# ymm6 = tmp[0] in all 4 lanes
	xorl	%r10d, %r10d

.Lp2a_main:
	cmpq	%rbx, %r10
	jge	.Lp2a_vtail

	vmovupd	(%r13,%r10), %ymm0
	vmulpd	%ymm6, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%r10)

	vmovupd	32(%r13,%r10), %ymm1
	vmulpd	%ymm6, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%r8,%r10)

	vmovupd	64(%r13,%r10), %ymm2
	vmulpd	%ymm6, %ymm2, %ymm2
	vmovupd	%ymm2, 64(%r8,%r10)

	vmovupd	96(%r13,%r10), %ymm3
	vmulpd	%ymm6, %ymm3, %ymm3
	vmovupd	%ymm3, 96(%r8,%r10)

	addq	$128, %r10
	jmp	.Lp2a_main

.Lp2a_vtail:
	cmpq	%r12, %r10
	jge	.Lp2a_stail

	vmovupd	(%r13,%r10), %ymm0
	vmulpd	%ymm6, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%r10)

	addq	$32, %r10
	jmp	.Lp2a_vtail

.Lp2a_stail:
	cmpq	%r11, %r10
	jge	.Lp2a_done

	vmovsd	(%r13,%r10), %xmm0
	vmulsd	%xmm6, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8,%r10)

	addq	$8, %r10
	jmp	.Lp2a_stail

.Lp2a_done:
	addq	%r11, %r13		# r13 = row 1 of A

# ------------------------------------------------------------------ phase 2b
# for i = 1 .. m-1:  y[j] += A[i][j] * tmp[i]

	movl	$1, %eax		# i = 1
.Lp2b_outer:
	cmpq	%rdi, %rax
	jge	.Ldone

	vbroadcastsd (%r9,%rax,8), %ymm6	# ymm6 = tmp[i] in all 4 lanes
	xorl	%r10d, %r10d

.Lp2b_main:
	cmpq	%rbx, %r10
	jge	.Lp2b_vtail

	vmovupd	(%r8,%r10), %ymm0
	vmulpd	(%r13,%r10), %ymm6, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%r10)

	vmovupd	32(%r8,%r10), %ymm1
	vmulpd	32(%r13,%r10), %ymm6, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%r8,%r10)

	vmovupd	64(%r8,%r10), %ymm2
	vmulpd	64(%r13,%r10), %ymm6, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	%ymm2, 64(%r8,%r10)

	vmovupd	96(%r8,%r10), %ymm3
	vmulpd	96(%r13,%r10), %ymm6, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, 96(%r8,%r10)

	addq	$128, %r10
	jmp	.Lp2b_main

.Lp2b_vtail:
	cmpq	%r12, %r10
	jge	.Lp2b_stail

	vmovupd	(%r8,%r10), %ymm0
	vmulpd	(%r13,%r10), %ymm6, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%r10)

	addq	$32, %r10
	jmp	.Lp2b_vtail

.Lp2b_stail:
	cmpq	%r11, %r10
	jge	.Lp2b_next

	vmovsd	(%r8,%r10), %xmm0
	vmulsd	(%r13,%r10), %xmm6, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8,%r10)

	addq	$8, %r10
	jmp	.Lp2b_stail

.Lp2b_next:
	addq	%r11, %r13		# advance one row of A
	incq	%rax
	jmp	.Lp2b_outer

# ------------------------------------------------------------------ epilogue
.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	atax, .-atax

	.section .note.GNU-stack,"",@progbits
