	.text
	.globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# Arguments:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A

syrk:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Store arguments
	mov	%rdi, %r8		# r8 = n
	mov	%rsi, %r9		# r9 = m
	mov	%rdx, %r10		# r10 = C
	mov	%rcx, %r11		# r11 = A
	vmovapd	%xmm0, %xmm14		# xmm14 = alpha (lower 64 bits)
	vmovapd	%xmm1, %xmm15		# xmm15 = beta  (lower 64 bits)

	# Loop over i from 0 to n-1
	xor	%r12, %r12		# r12 = i

.Lloop_i:
	cmp	%r8, %r12
	jge	.Ldone

	# Loop over j from 0 to i
	xor	%r13, %r13		# r13 = j

.Lloop_j:
	cmp	%r12, %r13
	jg	.Lnext_i

	# Compute dot product of row i and row j of A
	# Using vectorized loop over k
	xorpd	%xmm0, %xmm0
	vmovapd	%xmm0, %ymm1		# ymm1 = accumulator (4 doubles)

	# Precompute row offsets
	imul	%r9, %r12, %rax		# rax = i * m
	imul	%r9, %r13, %rbx		# rbx = j * m

	# k = 0
	xor	%r14, %r14		# r14 = k

.Lloop_k:
	cmp	%r9, %r14
	jge	.Lend_k

	# Load 4 doubles from A[i*m + k] and A[j*m + k]
	lea	(%r11,%rax,8), %rdx	# base[i]
	lea	(%r11,%rbx,8), %rcx	# base[j]
	vmovupd	(%rdx,%r14,8), %ymm2	# vector from row i
	vmovupd	(%rcx,%r14,8), %ymm3	# vector from row j

	# Multiply and add
	vfmadd231pd	%ymm2, %ymm3, %ymm1	# ymm1 += a_i * a_j

	add	$4, %r14
	jmp	.Lloop_k

.Lend_k:
	# Horizontal sum of ymm1 into scalar
	vextractf128	$1, %ymm1, %xmm2	# high 128 bits
	vaddpd	%xmm1, %xmm2, %xmm1	# combine halves
	vhaddpd	%xmm1, %xmm1, %xmm1	# horizontal add
	vmovddup	%xmm1, %xmm1		# duplicate low quadword
	vmovsd	%xmm1, %xmm0		# xmm0[0] = dot product (double)

	# Multiply by alpha
	vmulsd	%xmm14, %xmm0, %xmm0

	# Load C[i*n + j]
	imul	%r8, %r12, %rax		# rax = i * n
	add	%r13, %rax		# rax = i*n + j
	leaq	(%r10,%rax,8), %rdx	# ptr to C element
	vmovsd	(%rdx), %xmm1		# C_val

	# Multiply beta * C_val
	vmulsd	%xmm15, %xmm1, %xmm1

	# result = alpha*dot + beta*C_val
	vaddsd	%xmm1, %xmm0, %xmm0

	# Store back
	vmovsd	%xmm0, (%rdx)

	# Next j
	inc	%r13
	jmp	.Lloop_j

.Lnext_i:
	inc	%r12
	jmp	.Lloop_i

.Ldone:
	# Restore registers and return
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
