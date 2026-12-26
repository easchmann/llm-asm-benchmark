	.text
	.globl	trmv
	.type	trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# Register use (all caller-saved, no callee-saved registers touched,
# leaf function, no stack frame):
#   rdi  = outer-loop countdown (n .. 1)
#   rsi  = pointer to current row of L (advances by stride each row)
#   rdx  = base of x (constant)
#   rcx  = write pointer into y (advances by 8 each row)
#   r8   = row stride of L in bytes = 8*n
#   r9   = current row length in bytes = 8*(i+1)
#   r10  = inner-loop byte offset (shared by L row and x)
#   r11  = vector-loop end offset = r9 & -32
#   ymm0 = vector accumulator
#   ymm1 = L elements / product
#   ymm2 = x elements
#   xmm1, xmm2 = horizontal-reduction and tail scratch
trmv:
	movq	%rdi, %r8
	shlq	$3, %r8			# r8 = 8*n  (row stride in bytes)
	movl	$8, %r9d		# r9 = 8*(i+1), row 0 has 1 element

.Lrow:
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator = 0
	movq	%r9, %r11
	andq	$-32, %r11		# r11 = bytes covered by full 4x double vectors
	xorl	%r10d, %r10d		# offset = 0

	# --- vector loop: 4 doubles per iteration, 0 or more trips ---
.Lvec:
	cmpq	%r11, %r10
	jae	.Lvec_done
	vmovupd	(%rsi,%r10), %ymm1	# L[i][j..j+3]
	vmovupd	(%rdx,%r10), %ymm2	# x[j..j+3]
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %r10
	jmp	.Lvec
.Lvec_done:

	# --- horizontal reduction: ymm0 -> low double of xmm0 ---
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	# --- scalar tail: remaining (i+1) mod 4 elements, 0..3 trips ---
.Ltail:
	cmpq	%r9, %r10
	jae	.Ltail_done
	vmovsd	(%rsi,%r10), %xmm1	# L[i][j]
	vmulsd	(%rdx,%r10), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %r10
	jmp	.Ltail
.Ltail_done:

	vmovsd	%xmm0, (%rcx)		# y[i] = result (full overwrite)
	addq	$8, %rcx		# next y element
	addq	%r8, %rsi		# next row of L
	addq	$8, %r9			# next row is one element longer
	subq	$1, %rdi
	jne	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
