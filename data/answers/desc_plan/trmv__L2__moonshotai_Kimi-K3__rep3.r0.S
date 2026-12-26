	.text
	.globl	trmv
	.type	trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# Register use (all caller-saved, nothing pushed):
#   rdi = n (bound)              rdx = x base
#   rcx = running y pointer      rsi = vector-loop end offset (L base copied out)
#   r8  = row index i            r9  = pointer to current row of L
#   r10 = valid bytes in row = 8*(i+1)
#   r11 = row stride = 8*n
#   rax = byte offset within row / x (8*j)
trmv:
	movq	%rdi, %r11		# r11 = 8*n (row stride in bytes)
	shlq	$3, %r11

	movq	%rsi, %r9		# r9 = &row 0 of L
	xorq	%r8, %r8		# i = 0
	movq	$8, %r10		# row 0 has 8*(0+1) = 8 valid bytes

.Lrow:
	## ---- zero accumulator ----
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax		# byte offset = 0

	## ---- vector loop end = r10 & -32 ----
	movq	%r10, %rsi
	andq	$-32, %rsi

	## ---- vector loop: 4 doubles per iteration ----
.Lvec:
	cmpq	%rsi, %rax
	jae	.Lvec_done
	vmovupd	(%r9,%rax), %ymm1
	vmulpd	(%rdx,%rax), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rax
	jmp	.Lvec
.Lvec_done:

	## ---- horizontal reduce ymm0 -> scalar in xmm0 low lane ----
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# 2 partial sums
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low = xmm0 high
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0 low = total sum

	## ---- scalar tail loop (0-3 iterations) ----
.Ltail:
	cmpq	%r10, %rax
	jae	.Ltail_done
	vmovsd	(%r9,%rax), %xmm1
	vmulsd	(%rdx,%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	jmp	.Ltail
.Ltail_done:

	## ---- store y[i] ----
	vmovsd	%xmm0, (%rcx)

	## ---- advance to next row; continue while i < n ----
	addq	$8, %rcx		# y++
	addq	%r11, %r9		# next row of L
	addq	$8, %r10		# next row has one more element
	addq	$1, %r8
	cmpq	%rdi, %r8
	jl	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
