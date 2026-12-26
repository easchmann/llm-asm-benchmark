	.text
	.globl	bicg
	.type	bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# SysV register arguments:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
#   7th argument r is on the stack.
#
# Strategy: AVX (VEX-encoded, no FMA), 4 doubles per vector step, scalar tails.
# The per-row dot product q[i] is accumulated in 4 vector lanes and then
# reduced, so its rounding order differs slightly from a strict left-to-right sum.

bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	# 7th argument: 4 pushes = 32 bytes, plus return address = 8 bytes
	movq	40(%rsp), %r10		# r10 = r

	movq	%rdi, %r14
	andq	$-4, %r14		# r14 = m rounded down to a multiple of 4
	movq	%rdi, %r13
	shlq	$3, %r13		# r13 = row stride in bytes (m * 8)

	# ---- s[0..m) = 0 ----
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%ebx, %ebx
.Lzero_vec:
	cmpq	%r14, %rbx
	jae	.Lzero_tail
	vmovupd	%ymm0, (%rcx,%rbx,8)
	addq	$4, %rbx
	jmp	.Lzero_vec
.Lzero_tail:
	cmpq	%rdi, %rbx
	jae	.Lzero_done
	vmovsd	%xmm0, (%rcx,%rbx,8)
	incq	%rbx
	jmp	.Lzero_tail
.Lzero_done:

	# ---- main loop over rows ----
	xorl	%r12d, %r12d		# i = 0
	movq	%rdx, %r11		# r11 = &A[i*m]
.Lrow:
	cmpq	%rsi, %r12
	jae	.Ldone

	vbroadcastsd	(%r10,%r12,8), %ymm15	# ymm15 = r[i] in all lanes
	vxorpd	%ymm1, %ymm1, %ymm1		# vector accumulator for q[i]
	xorl	%ebx, %ebx			# j = 0

	# vector part: j in [0, m - m%4)
.Lvec:
	cmpq	%r14, %rbx
	jae	.Lvec_done
	vmovupd	(%r11,%rbx,8), %ymm2		# A[i][j..j+3]
	vmovupd	(%r9,%rbx,8), %ymm3		# p[j..j+3]
	vmulpd	%ymm3, %ymm2, %ymm4		# A * p
	vaddpd	%ymm4, %ymm1, %ymm1		# q accumulate
	vmulpd	%ymm2, %ymm15, %ymm5		# r[i] * A
	vmovupd	(%rcx,%rbx,8), %ymm6		# s[j..j+3]
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%rcx,%rbx,8)
	addq	$4, %rbx
	jmp	.Lvec
.Lvec_done:

	# horizontal reduction of ymm1 into lane 0 of xmm1
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1

	# scalar tail: j in [m - m%4, m)
.Ltail:
	cmpq	%rdi, %rbx
	jae	.Ltail_done
	vmovsd	(%r11,%rbx,8), %xmm2		# A[i][j]
	vmovsd	(%r9,%rbx,8), %xmm3		# p[j]
	vmulsd	%xmm3, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm1, %xmm1		# q accumulate
	vmulsd	%xmm2, %xmm15, %xmm5		# r[i] * A[i][j]
	vmovsd	(%rcx,%rbx,8), %xmm6		# s[j]
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%rcx,%rbx,8)
	incq	%rbx
	jmp	.Ltail
.Ltail_done:

	vmovsd	%xmm1, (%r8,%r12,8)		# q[i] = result

	addq	%r13, %r11			# next row
	incq	%r12
	jmp	.Lrow

.Ldone:
	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
