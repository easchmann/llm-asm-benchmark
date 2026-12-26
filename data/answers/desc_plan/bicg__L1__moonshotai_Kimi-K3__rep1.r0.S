	.text
	.globl	bicg
	.type	bicg, @function
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p,
# 8(%rsp) = r (at entry, before any push)
bicg:
	movq	8(%rsp), %rax		# %rax = r (load stack arg before pushes)
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	movq	%rdi, %r12
	andq	$-4, %r12		# %r12 = m4 = m rounded down to multiple of 4
	movq	%rdi, %r13
	shlq	$3, %r13		# %r13 = row stride = m * 8 bytes
	movq	%rdx, %r11		# %r11 = pointer to current row of A
	xorl	%r10d, %r10d		# %r10 = i = 0
	vxorpd	%ymm0, %ymm0, %ymm0	# all zeros

	# ---- Pass 1: s[j] = 0 for j = 0 .. m-1 ----
	xorl	%ebx, %ebx		# %rbx = j = 0
.Lzero_vec:
	cmpq	%r12, %rbx
	jge	.Lzero_tail
	vmovupd	%ymm0, (%rcx,%rbx,8)	# s[j..j+3] = 0
	addq	$4, %rbx
	jmp	.Lzero_vec
.Lzero_tail:
	cmpq	%rdi, %rbx
	jge	.Lzero_done
	vmovsd	%xmm0, (%rcx,%rbx,8)	# s[j] = 0
	incq	%rbx
	jmp	.Lzero_tail
.Lzero_done:

	# ---- Pass 2: outer loop over rows i = 0 .. n-1 ----
.Lrow:
	cmpq	%rsi, %r10
	jge	.Ldone
	vbroadcastsd (%rax,%r10,8), %ymm5	# ymm5 = r[i] in all 4 lanes
	vxorpd	%ymm1, %ymm1, %ymm1	# ymm1 = q[i] accumulator
	xorl	%ebx, %ebx		# j = 0

	# Inner vector loop: j < m4, 4 columns at a time
.Lvec:
	cmpq	%r12, %rbx
	jge	.Lreduce
	vmovupd	(%r11,%rbx,8), %ymm2		# ymm2 = A[i][j..j+3]
	vmulpd	(%r9,%rbx,8), %ymm2, %ymm3	# ymm3 = A[i][j]*p[j] ...
	vaddpd	%ymm3, %ymm1, %ymm1		# q[i] accumulator += product
	vmulpd	%ymm5, %ymm2, %ymm4		# ymm4 = r[i] * A[i][j..j+3]
	vaddpd	(%rcx,%rbx,8), %ymm4, %ymm4	# ymm4 += s[j..j+3]
	vmovupd	%ymm4, (%rcx,%rbx,8)		# s[j..j+3] = ymm4
	addq	$4, %rbx
	jmp	.Lvec

	# Horizontal reduction of ymm1 into low double of xmm1
.Lreduce:
	vextractf128 $1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd %xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1		# xmm1 low = vector part of q[i]

	# Inner scalar tail loop: j < m, one column at a time
.Ltail:
	cmpq	%rdi, %rbx
	jge	.Lstore_q
	vmovsd	(%r11,%rbx,8), %xmm2		# xmm2 = A[i][j]
	vmulsd	(%r9,%rbx,8), %xmm2, %xmm3	# xmm3 = A[i][j] * p[j]
	vaddsd	%xmm3, %xmm1, %xmm1		# q[i] += product
	vmulsd	%xmm5, %xmm2, %xmm4		# xmm4 = r[i] * A[i][j]
	vaddsd	(%rcx,%rbx,8), %xmm4, %xmm4	# xmm4 += s[j]
	vmovsd	%xmm4, (%rcx,%rbx,8)		# s[j] = xmm4
	incq	%rbx
	jmp	.Ltail

.Lstore_q:
	vmovsd	%xmm1, (%r8,%r10,8)		# q[i] = result
	addq	%r13, %r11			# advance to next row of A
	incq	%r10
	jmp	.Lrow

.Ldone:
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
