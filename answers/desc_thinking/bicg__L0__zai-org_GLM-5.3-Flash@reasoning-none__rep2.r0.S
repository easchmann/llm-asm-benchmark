# bicg — x86-64 GNU assembly (AT&T syntax), System V ABI
#
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#   s[i] = 0.0                    for i in [0,m)
#   then for each row i in [0,n):
#       q[i] = sum_j A[i*m+j]*p[j]
#       s[j] += r[i]*A[i*m+j]
#
# Vectorized with 256-bit AVX (4 doubles per vector). Tail elements of the
# row are handled scalar. Only caller-saved registers are used.

	.text
	.globl	bicg
	.type	bicg, @function
	.p2align 4
bicg:
	# args: m=%rdi  n=%rsi  A=%rdx  s=%rcx  q=%r8  p=%r9  r=8(%rsp)
	movq	8(%rsp), %r10		# r10 = r (runs through r[0..n-1])
	movq	%rdi, %r11		# r11 = m

	# ---------------- zero s[0 .. m-1] ----------------
	vpxor	%ymm0, %ymm0, %ymm0	# ymm0 = +0.0 x4
	xorl	%eax, %eax		# rax = element index j
	movq	%r11, %rdi
	andq	$-4, %rdi		# rdi = largest multiple of 4 <= m
.Lzero_vec:
	cmpq	%rdi, %rax
	jae	.Lzero_tail
	vmovupd	%ymm0, (%rcx,%rax,8)	# s[j..j+3] = 0
	addq	$4, %rax
	jmp	.Lzero_vec
.Lzero_tail:
	cmpq	%r11, %rax
	jae	.Lzero_done
	vmovsd	%xmm0, (%rcx,%rax,8)	# s[j] = 0.0
	incq	%rax
	jmp	.Lzero_tail
.Lzero_done:

	# ---------------- main loop over rows ----------------
	.p2align 4
.Lrow_loop:
	vbroadcastsd	(%r10), %ymm4	# ymm4 = r[i] in all lanes
	vpxor	%ymm1, %ymm1, %ymm1	# ymm1 = q vector accumulator
	vpxor	%xmm5, %xmm5, %xmm5	# xmm5 = q scalar accumulator (tail)
	xorl	%eax, %eax		# j = 0
	movq	%r11, %rdi
	andq	$-4, %rdi		# vector part length of the row
.Lvec_loop:
	cmpq	%rdi, %rax
	jae	.Lvec_done
	vmovupd	(%rdx,%rax,8), %ymm0	# A[i*m+j .. j+3]
	vmovupd	(%r9,%rax,8), %ymm2	# p[j .. j+3]
	vmulpd	%ymm2, %ymm0, %ymm3	# A*p
	vaddpd	%ymm3, %ymm1, %ymm1	# qacc += A*p
	vmulpd	%ymm4, %ymm0, %ymm3	# r[i]*A
	vaddpd	(%rcx,%rax,8), %ymm3, %ymm3	 # + s[j..j+3]
	vmovupd	%ymm3, (%rcx,%rax,8)	 # s[j..j+3] = result
	addq	$4, %rax
	jmp	.Lvec_loop
.Lvec_done:
.Ltail_loop:
	cmpq	%r11, %rax
	jae	.Ltail_done
	vmovsd	(%rdx,%rax,8), %xmm0	# a = A[i*m+j]
	vmulsd	%xmm4, %xmm0, %xmm2	# a*r[i]
	vaddsd	(%rcx,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rcx,%rax,8)	# s[j] += r[i]*a
	vmovsd	(%r9,%rax,8), %xmm3	# p[j]
	vmulsd	%xmm3, %xmm0, %xmm0	# a*p[j]
	vaddsd	%xmm0, %xmm5, %xmm5	# scalar q accumulator
	incq	%rax
	jmp	.Ltail_loop
.Ltail_done:

	# q[i] = sum of the 4 accumulator lanes + scalar tail
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1	# [d0+d2, d1+d3]
	vunpckhpd	%xmm1, %xmm1, %xmm2	 # [d1+d3, d1+d3]
	vaddsd	%xmm2, %xmm1, %xmm1	# full 4-lane total in low lane
	vaddsd	%xmm5, %xmm1, %xmm1	# + scalar tail
	vmovsd	%xmm1, (%r8)		# q[i] = result

	addq	$8, %r8			# q++
	addq	$8, %r10		# r++
	lea	(%rdx,%r11,8), %rdx	# A row pointer += m doubles
	decq	%rsi
	jne	.Lrow_loop

	vzeroupper
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
