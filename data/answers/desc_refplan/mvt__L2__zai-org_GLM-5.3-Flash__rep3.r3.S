# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# x1[i] += sum_j A[i*n+j]*y_1[j]
# x2[j] += sum_i A[i*n+j]*y_2[i]
# GNU assembler, AT&T syntax, System V x86-64. Uses AVX (no FMA, no AVX-512).

	.text
	.globl mvt
	.type  mvt, @function
mvt:
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & ~3, vector (4-column) bound
	xorl	%r10d, %r10d		# r10 = i (row index)

.Lrow:
	# --- per-row setup ---
	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = accumulator for row i dot y_1
	vmovsd	(%r8,%r10,8), %xmm3	# y_2[i]
	vbroadcastsd %xmm3, %ymm3	# ymm3 = y_2[i] in all lanes
	xorl	%r11d, %r11d		# r11 = j (column index), r9 points at row i

	# --- vector part: j in [0, n & ~3), step 4 ---
.Lvec:
	cmpq	%rax, %r11
	jae	.Lreduce
	vmovupd	(%r9,%r11,8), %ymm4	# A[i][j..j+3]
	vmovupd	(%rcx,%r11,8), %ymm5	# y_1[j..j+3]
	vmulpd	%ymm5, %ymm4, %ymm5	# A * y_1[j..j+3]
	vaddpd	%ymm5, %ymm2, %ymm2	# acc += A * y_1[j..j+3]
	vmulpd	%ymm3, %ymm4, %ymm4	# A * y_2[i]
	vaddpd	(%rdx,%r11,8), %ymm4, %ymm5
	vmovupd	%ymm5, (%rdx,%r11,8)	# x2[j..j+3] += A * y_2[i]
	addq	$4, %r11
	jmp	.Lvec

	# --- reduce ymm2 (4 doubles) to a scalar sum in xmm4 ---
.Lreduce:
	vextractf128 $1, %ymm2, %xmm4	# xmm4 = {m2, m3}
	vaddpd	%xmm4, %xmm2, %xmm4	# xmm4 = {m0+m2, m1+m3}
	vhaddpd	%xmm4, %xmm4, %xmm4	# xmm4 lane0 = total of the 4 lanes

	# --- scalar tail: j in [n & ~3, n) ---
.Lscl:
	cmpq	%rdi, %r11
	jae	.Lrowend
	vmovsd	(%r9,%r11,8), %xmm5	# A[i][j]
	vmulsd	(%rcx,%r11,8), %xmm5, %xmm5	# A[i][j] * y_1[j]
	vaddsd	%xmm5, %xmm4, %xmm4	# sum += that
	vmovsd	(%r9,%r11,8), %xmm6	# A[i][j]
	vmulsd	%xmm3, %xmm6, %xmm6	# A[i][j] * y_2[i]
	vaddsd	(%rdx,%r11,8), %xmm6, %xmm6
	vmovsd	%xmm6, (%rdx,%r11,8)	# x2[j] += that
	incq	%r11
	jmp	.Lscl

	# --- finish the row: x1[i] += sum ---
.Lrowend:
	vaddsd	(%rsi,%r10,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%r10,8)

	# advance A row pointer by n doubles, next row
	leaq	(%r9,%rdi,8), %r9
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Lrow

	vzeroupper
	ret
	.size	mvt, .-mvt
