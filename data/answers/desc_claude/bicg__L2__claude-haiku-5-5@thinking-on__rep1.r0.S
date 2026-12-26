# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 7th arg r at 8(%rsp) on entry
#
# Computes s = A^T r and q = A p in one pass over the rows of A.
# Uses AVX (256-bit vmulpd/vaddpd) with a scalar tail; no FMA, no AVX-512.

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	# Load 7th argument (r) before any pushes change the stack offset.
	movq	8(%rsp), %r10

	pushq	%r12
	pushq	%r13

	# ---- Zero s[0..m-1] ----
	xorl	%eax, %eax
	movq	%rdi, %r11
	andq	$-4, %r11
	vxorpd	%ymm0, %ymm0, %ymm0
.Lzero_vec:
	cmpq	%r11, %rax
	jge	.Lzero_tail
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vec
.Lzero_tail:
	cmpq	%rdi, %rax
	jge	.Lzero_done
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lzero_tail
.Lzero_done:

	# ---- Main loop over rows ----
	xorl	%r11d, %r11d		# i = 0
	movq	%rdx, %r12		# r12 = current row pointer
	movq	%rdi, %r13
	andq	$-4, %r13		# r13 = vector limit for j

.Lrow_loop:
	cmpq	%rsi, %r11
	jge	.Ldone

	vbroadcastsd (%r10,%r11,8), %ymm1	# ymm1 = r[i] in all lanes
	vxorpd	%ymm2, %ymm2, %ymm2		# vector dot accumulator for q[i]
	xorl	%eax, %eax			# j = 0

.Lvec_loop:
	cmpq	%r13, %rax
	jge	.Lvec_done
	vmovupd	(%r12,%rax,8), %ymm3		# A[i][j..j+3]
	# s[j..j+3] += A[i][j..j+3] * r[i]
	vmulpd	%ymm1, %ymm3, %ymm4
	vaddpd	(%rcx,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rax,8)
	# dot += A[i][j..j+3] * p[j..j+3]
	vmulpd	(%r9,%rax,8), %ymm3, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Lvec_loop

.Lvec_done:
	# Horizontal sum of ymm2 into xmm2[0]
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

.Ltail_loop:
	cmpq	%rdi, %rax
	jge	.Ltail_done
	vmovsd	(%r12,%rax,8), %xmm3		# A[i][j]
	vmulsd	%xmm1, %xmm3, %xmm4
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)		# s[j] += A[i][j]*r[i]
	vmulsd	(%r9,%rax,8), %xmm3, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2		# dot += A[i][j]*p[j]
	incq	%rax
	jmp	.Ltail_loop

.Ltail_done:
	vmovsd	%xmm2, (%r8,%r11,8)		# q[i] = dot
	incq	%r11
	leaq	(%r12,%rdi,8), %r12		# next row
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	ret

	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
