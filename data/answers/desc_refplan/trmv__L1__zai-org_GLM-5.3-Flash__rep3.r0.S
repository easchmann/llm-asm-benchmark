# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j=0..i} L[i][j] * x[j], L row-major, only j <= i used.
# AT&T syntax, System V x86-64, GNU assembler.

	.text
	.globl	trmv
trmv:
	# rdi = n, rsi = L, rdx = x, rcx = y
	mov	%rdi, %rax		# rax = n (loop limit)
	shl	$3, %rdi		# rdi = 8*n (row-to-row stride)
	xor	%r8d, %r8d		# i = 0

row_loop:
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0
	lea	1(%r8), %r10		# r10 = i + 1 (entries used in this row)
	mov	%r10, %r11
	and	$-4, %r11		# r11 = largest multiple of 4 <= i+1
	xor	%r9d, %r9d		# j = 0

vec_loop:
	cmp	%r11, %r9
	jge	scalar_setup
	vmovupd	(%rdx,%r9,8), %ymm1	# x[j..j+3]
	vmulpd	(%rsi,%r9,8), %ymm1, %ymm1	# L[i][j..j+3] * x[j..j+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$4, %r9
	jmp	vec_loop

scalar_setup:
	# reduce ymm0 (4 partial sums) into xmm0 low lane
	vextractf128 $1, %ymm0, %xmm1	# xmm1 = s2, s3
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = s0+s2, s1+s3
	vunpckhpd %xmm0, %xmm0, %xmm1	# xmm1 = s1+s3 in both lanes
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 = s0+s1+s2+s3

scalar_loop:
	cmp	%r10, %r9		# j <= i ?
	jge	store
	vmovsd	(%rdx,%r9,8), %xmm1	# x[j]
	vmulsd	(%rsi,%r9,8), %xmm1, %xmm1	# L[i][j] * x[j]
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%r9
	jmp	scalar_loop

store:
	vmovsd	%xmm0, (%rcx,%r8,8)	# y[i] = sum
	add	%rdi, %rsi		# advance row pointer by 8*n bytes
	inc	%r8
	cmp	%rax, %r8
	jb	row_loop		# while i < n

	vzeroupper
	ret
	.type	trmv, @function
	.size	trmv, .-trmv
