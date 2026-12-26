# -----------------------------------------------------------------------------
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
#   rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
#
# 5-point Jacobi stencil: each step computes B from A, then A from B,
# updating only interior elements 1 <= i,j <= n-2.  Borders are never written.
#
# Register use:
#   rdi  timestep counter          rbx  row counter (W rows per pass)
#   rsi  pass counter (2/step)     rbp  byte offset 8*j within a row
#   rdx  current source pointer    rax  per-row loop counter
#   rcx  current destination ptr   r8   row stride in bytes = 8*n
#   r9   W = n-2 (interior size)   r14  nv  = W/4 vectors per row
#   r10  src row i-1               r15  rem = W mod 4 scalar tail count
#   r11  src row i                 ymm15/xmm15  broadcast constant 0.2
#   r12  src row i+1
#   r13  dst row i
#
# Two passes per timestep; source/destination are exchanged after each pass,
# so after the two exchanges everything is back in place for the next step.
# No other function is called.
# -----------------------------------------------------------------------------
	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	test	%rdi, %rdi
	jz	.Ldone				# tsteps == 0: nothing to do

	mov	%rsi, %r8
	shl	$3, %r8				# r8  = 8*n, row stride in bytes
	lea	-2(%rsi), %r9			# r9  = W = n-2
	mov	%r9, %r14
	shr	$2, %r14			# r14 = W/4  (4-wide iterations)
	mov	%r9, %r15
	and	$3, %r15			# r15 = W mod 4 (scalar tail)
	vbroadcastsd .LC0(%rip), %ymm15		# 0.2 in all four lanes

.Lstep:						# one timestep = two passes
	mov	$2, %esi			# pass counter (n no longer needed)

.Lpass:
	mov	%rdx, %r10			# src row i-1, starts at row 0
	lea	(%rdx,%r8), %r11		# src row i,   starts at row 1
	lea	(%rdx,%r8,2), %r12		# src row i+1, starts at row 2
	lea	(%rcx,%r8), %r13		# dst row i,   starts at row 1
	mov	%r9, %rbx			# W interior rows (W >= 1)

.Lrow:
	mov	$8, %ebp			# rbp = 8*j, start at j = 1

	mov	%r14, %rax
	test	%rax, %rax
	jz	.Ltail_setup
.Lvec4:						# columns j .. j+3
	vmovupd	(%r11,%rbp), %ymm0		# center: src[i][j]
	vaddpd	-8(%r11,%rbp), %ymm0, %ymm0	# + left:  src[i][j-1]
	vaddpd	8(%r11,%rbp), %ymm0, %ymm0	# + right: src[i][j+1]
	vaddpd	(%r12,%rbp), %ymm0, %ymm0	# + below: src[i+1][j]
	vaddpd	(%r10,%rbp), %ymm0, %ymm0	# + above: src[i-1][j]
	vmulpd	%ymm15, %ymm0, %ymm0		# * 0.2
	vmovupd	%ymm0, (%r13,%rbp)		# dst[i][j]
	add	$32, %rbp
	dec	%rax
	jnz	.Lvec4

.Ltail_setup:
	mov	%r15, %rax
	test	%rax, %rax
	jz	.Lrow_next
.Ltail:						# 1..3 remaining columns, scalar
	vmovsd	(%r11,%rbp), %xmm0
	vaddsd	-8(%r11,%rbp), %xmm0, %xmm0
	vaddsd	8(%r11,%rbp), %xmm0, %xmm0
	vaddsd	(%r12,%rbp), %xmm0, %xmm0
	vaddsd	(%r10,%rbp), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%rbp)
	add	$8, %rbp
	dec	%rax
	jnz	.Ltail

.Lrow_next:
	add	%r8, %r10			# advance all four row pointers
	add	%r8, %r11
	add	%r8, %r12
	add	%r8, %r13
	dec	%rbx
	jnz	.Lrow

	xchg	%rdx, %rcx			# swap source/destination
	dec	%rsi
	jnz	.Lpass				# second pass of this timestep

	dec	%rdi
	jnz	.Lstep				# next timestep

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	jacobi2d, .-jacobi2d

	.section .rodata
	.align 8
.LC0:
	.double	0.2

	.section .note.GNU-stack,"",@progbits
