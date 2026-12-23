	.text
	.globl	cross_accumulate
	.type	cross_accumulate, @function

# void cross_accumulate(const double *b, double *v, long n,
#                       const double *K, double *u, const double *c)
#
# SysV arguments:
#   rdi = b, rsi = v, rdx = n, rcx = K, r8 = u, r9 = c
#
# Each matrix column is processed once.  For column j:
#   u[i] += K[j*n+i] * b[j]
#   v[j] += sum_i K[j*n+i] * c[i]

cross_accumulate:
	pushq	%rbx

	movq	%rdx, %r10
	shlq	$3, %r10                # r10 = column stride in bytes
	movq	%rdx, %r11              # r11 = number of columns remaining

	.p2align 4
.Lcolumn_loop:
	vbroadcastsd	(%rdi), %ymm3    # ymm3 = b[j] in all four lanes
	vxorpd	%ymm0, %ymm0, %ymm0    # vector accumulator for v[j]

	xorl	%eax, %eax              # rax = byte offset within column
	movq	%rdx, %rbx
	andq	$-4, %rbx
	shlq	$3, %rbx                # rbx = end of four-wide part

	.p2align 4
.Lvector_loop:
	cmpq	%rbx, %rax
	jae	.Lreduce_dot

	vmovupd	(%rcx,%rax), %ymm1      # four K values
	vmulpd	%ymm3, %ymm1, %ymm2     # K values * b[j]
	vaddpd	(%r8,%rax), %ymm2, %ymm2
	vmovupd	%ymm2, (%r8,%rax)       # update four elements of u

	vmulpd	(%r9,%rax), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0     # accumulate K values * c values

	addq	$32, %rax
	jmp	.Lvector_loop

.Lreduce_dot:
	# Reduce the four lanes of ymm0 to a scalar in xmm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Handle the remaining zero through three elements.
	.p2align 4
.Lscalar_loop:
	cmpq	%r10, %rax
	jae	.Lstore_v

	vmovsd	(%rcx,%rax), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm2
	vaddsd	(%r8,%rax), %xmm2, %xmm2
	vmovsd	%xmm2, (%r8,%rax)

	vmulsd	(%r9,%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %rax
	jmp	.Lscalar_loop

.Lstore_v:
	vaddsd	(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)

	addq	%r10, %rcx              # next matrix column
	addq	$8, %rdi                # next element of b
	addq	$8, %rsi                # next element of v
	decq	%r11
	jne	.Lcolumn_loop

	vzeroupper
	popq	%rbx
	ret

	.size	cross_accumulate, .-cross_accumulate
	.section	.note.GNU-stack,"",@progbits
