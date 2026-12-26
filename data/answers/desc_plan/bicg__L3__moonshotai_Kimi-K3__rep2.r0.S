	.text
	.globl	bicg
	.type	bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
#	rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
#
# Register use after prologue:
#	rdi = m			rsi = n
#	rax = pointer to current row A[i][0] (advances by r10 per row)
#	rdx = base of r		rcx = base of s
#	r8  = base of q		r9  = base of p
#	r10 = row stride in bytes (8*m)		r11 = i (row index)
#	rbx = j (column index)			rbp = m & ~3 (vector bound)
#
# Computes q = A*p and s = A^T*r in one fused pass over A:
# for each row i: q[i] = sum_j A[i][j]*p[j];  s[j] += r[i]*A[i][j] for all j.

bicg:
	movq	%rdx, %rax		# rax = running row pointer (A + i*m initially i=0)
	movq	8(%rsp), %rdx		# rdx = r (7th arg, on stack; load before pushes)
	pushq	%rbx
	pushq	%rbp
	movq	%rdi, %r10
	shlq	$3, %r10		# r10 = 8*m = row stride in bytes
	movq	%rdi, %rbp
	andq	$-4, %rbp		# rbp = m & ~3 = vector loop bound (elements)

	/* ---- pre-pass: s[0..m-1] = 0 (s accumulates across all rows) ---- */
	vxorpd	%ymm6, %ymm6, %ymm6	# ymm6 = 0.0 x4
	xorl	%ebx, %ebx		# j = 0
.Lzs_vec:
	cmpq	%rbp, %rbx
	jge	.Lzs_scalar
	vmovupd	%ymm6, (%rcx,%rbx,8)	# s[j..j+3] = 0
	addq	$4, %rbx
	jmp	.Lzs_vec
.Lzs_scalar:
	cmpq	%rdi, %rbx
	jge	.Lzs_done
	movq	$0, (%rcx,%rbx,8)	# s[j] = 0
	addq	$1, %rbx
	jmp	.Lzs_scalar
.Lzs_done:

	/* ---- outer loop over rows: for (i = 0; i < n; i++) ---- */
	xorl	%r11d, %r11d		# i = 0
.Louter:
	vbroadcastsd (%rdx,%r11,8), %ymm0	# all 4 lanes = r[i]; xmm0 low = scalar r[i]
	vxorpd	%ymm4, %ymm4, %ymm4	# ymm4 = 4 partial sums for q[i]
	xorl	%ebx, %ebx		# j = 0

	/* inner vector loop: 4 columns per iteration */
.Lin_vec:
	cmpq	%rbp, %rbx
	jge	.Lreduce
	vmovupd	(%rax,%rbx,8), %ymm1	# ymm1 = A[i][j..j+3]
	vmovupd	(%r9,%rbx,8), %ymm2	# ymm2 = p[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm2	# ymm2 = A[i][j..]*p[j..]
	vaddpd	%ymm2, %ymm4, %ymm4	# q partial sums
	vmulpd	%ymm1, %ymm0, %ymm3	# ymm3 = r[i]*A[i][j..]
	vmovupd	(%rcx,%rbx,8), %ymm5	# ymm5 = s[j..j+3]
	vaddpd	%ymm3, %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rbx,8)	# s[j..j+3] += r[i]*A[i][j..]
	addq	$4, %rbx
	jmp	.Lin_vec

	/* reduce ymm4 to one scalar before scalar tail (scalar ops would
	   zero the upper lanes of ymm4, so this must come first) */
.Lreduce:
	vextractf128 $1, %ymm4, %xmm5	# xmm5 = lanes 2,3
	vaddpd	%xmm5, %xmm4, %xmm4	# lanes 0,1 = lane0+lane2, lane1+lane3
	vunpckhpd %xmm4, %xmm4, %xmm5	# xmm5 low = old lane 1
	vaddsd	%xmm5, %xmm4, %xmm4	# xmm4 low = dot product so far

	/* inner scalar tail loop: remaining m mod 4 columns */
.Lin_scalar:
	cmpq	%rdi, %rbx
	jge	.Lstore_q
	vmovsd	(%rax,%rbx,8), %xmm1	# xmm1 = A[i][j]
	vmulsd	(%r9,%rbx,8), %xmm1, %xmm2	# xmm2 = A[i][j]*p[j]
	vaddsd	%xmm2, %xmm4, %xmm4	# q[i] += A[i][j]*p[j]
	vmulsd	%xmm1, %xmm0, %xmm3	# xmm3 = r[i]*A[i][j]
	vmovsd	(%rcx,%rbx,8), %xmm5	# xmm5 = s[j]
	vaddsd	%xmm3, %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx,%rbx,8)	# s[j] += r[i]*A[i][j]
	addq	$1, %rbx
	jmp	.Lin_scalar

.Lstore_q:
	vmovsd	%xmm4, (%r8,%r11,8)	# q[i] = row i . p
	addq	%r10, %rax		# advance to next row of A
	addq	$1, %r11
	cmpq	%rsi, %r11
	jl	.Louter

	vzeroupper
	popq	%rbp
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
