	.text
	.globl	cholesky
	.type	cholesky, @function
# long cholesky(long n, double *A)
#   rdi = n, rsi = A (row-major n x n, 8-byte doubles)
cholesky:
	pushq	%rbx
	leaq	(,%rdi,8), %rbx		# rbx = row stride in bytes (n*8)
	xorq	%r8, %r8		# r8  = j
	movq	%rsi, %r9		# r9  = &A[j][0]

.Louter:
	# ---- d = A[j][j] - sum_{k<j} A[j][k]^2 ----
	vmovsd	(%r9,%r8,8), %xmm0	# xmm0 = d = A[j][j]
	vxorpd	%ymm1, %ymm1, %ymm1	# vector accumulator
	xorq	%rcx, %rcx		# k = 0
	movq	%r8, %rax
	andq	$-4, %rax		# vector bound = j & ~3
.Lsq_vec:
	cmpq	%rax, %rcx
	jae	.Lsq_vec_done
	vmovupd	(%r9,%rcx,8), %ymm2
	vmulpd	%ymm2, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$4, %rcx
	jmp	.Lsq_vec
.Lsq_vec_done:
	# horizontal sum of ymm1 -> xmm1
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0	# d -= vector sum
.Lsq_tail:
	cmpq	%r8, %rcx
	jae	.Lsq_done
	vmovsd	(%r9,%rcx,8), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vsubsd	%xmm2, %xmm0, %xmm0	# d -= A[j][k]^2
	incq	%rcx
	jmp	.Lsq_tail
.Lsq_done:
	# ---- if !(d > 0) return j+1 ----
	vxorpd	%xmm1, %xmm1, %xmm1
	vucomisd	%xmm1, %xmm0	# compare d vs 0.0
	ja	.Lpositive		# taken iff d > 0 (ordered)
	leaq	1(%r8), %rax
	vzeroupper
	popq	%rbx
	ret

.Lpositive:
	vsqrtsd	%xmm0, %xmm0, %xmm0	# xmm0 = s = sqrt(d)
	vmovsd	%xmm0, (%r9,%r8,8)	# A[j][j] = s

	# ---- for i = j+1 .. n-1 ----
	leaq	1(%r8), %r10		# r10 = i
	cmpq	%rdi, %r10
	jae	.Lnext_j
	leaq	(%r9,%rbx), %r11	# r11 = &A[i][0]
.Lrow:
	# v = A[i][j] - sum_{k<j} A[i][k]*A[j][k]
	vmovsd	(%r11,%r8,8), %xmm3	# xmm3 = v = A[i][j]
	vxorpd	%ymm1, %ymm1, %ymm1
	xorq	%rcx, %rcx		# k = 0
	movq	%r8, %rax
	andq	$-4, %rax		# vector bound
.Ldot_vec:
	cmpq	%rax, %rcx
	jae	.Ldot_vec_done
	vmovupd	(%r11,%rcx,8), %ymm2
	vmulpd	(%r9,%rcx,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$4, %rcx
	jmp	.Ldot_vec
.Ldot_vec_done:
	# horizontal sum of ymm1 -> xmm1
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm3, %xmm3	# v -= vector dot
.Ldot_tail:
	cmpq	%r8, %rcx
	jae	.Ldot_done
	vmovsd	(%r9,%rcx,8), %xmm4
	vmulsd	(%r11,%rcx,8), %xmm4, %xmm4
	vsubsd	%xmm4, %xmm3, %xmm3	# v -= A[j][k]*A[i][k]
	incq	%rcx
	jmp	.Ldot_tail
.Ldot_done:
	vdivsd	%xmm0, %xmm3, %xmm3	# v /= s
	vmovsd	%xmm3, (%r11,%r8,8)	# A[i][j] = v
	incq	%r10
	addq	%rbx, %r11
	cmpq	%rdi, %r10
	jb	.Lrow

.Lnext_j:
	incq	%r8
	addq	%rbx, %r9
	cmpq	%rdi, %r8
	jb	.Louter

	xorq	%rax, %rax		# return 0
	vzeroupper
	popq	%rbx
	ret
	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
