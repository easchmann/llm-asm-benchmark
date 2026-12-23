	.globl jacobi1d
	.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
	push	%rbp
	mov	%rsp, %rbp
	
	# Save callee-saved registers we'll use
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	# Compute vector counts
	mov	%rsi, %r8		# r8 = n
	sub	$2, %r8			# r8 = n-2 (number of interior points)
	
	# Number of double elements per vector (4 for AVX2)
	mov	%r8, %r9
	shr	$2, %r9			# r9 = n_vec = (n-2) / 4 full vectors
	lea	(%r9,%r9,2), %rax	# rax = 3 * n_vec (for indexing)
	shl	$1, %rax		# rax = 6 * n_vec (8 bytes per double, 3 indices)
	
	# Scalar remainder count
	mov	%r8, %r10
	and	$3, %r10		# r10 = remainder (0-3)
	
	# Pointers to interior starts (after boundary element)
	lea	8(%rdx), %r11		# A_interior = A + 1
	lea	8(%rcx), %r12		# B_interior = B + 1
	
	# Outer loop over tsteps
	mov	%rdi, %r13
	xor	%r14, %r14		# t = 0
.Ltloop:
	cmp	%r13, %r14
	jge	.Ldone
	
	# ========== Phase 1: B[i] = (A[i-1] + A[i] + A[i+1])/3 ==========
	xor	%r15, %r15		# vector index offset counter
	xor	%rbx, %rbx		# scalar working index
	
	# Vectorized portion
	test	%r9, %r9
	jz	.Lvec_done_B
	
	# Use unaligned loads since we don't know alignment
	mov	%r11, %rax		# A_ptr
	mov	%r12, %rbx		# B_ptr
	
.Lvec_loop_B:
	vmovupd	-8(%rax), %ymm0		# A[i-1] for 4 i's
	vmovupd	(%rax), %ymm1		# A[i]
	vmovupd	8(%rax), %ymm2		# A[i+1]
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	.Lthirds(%rip), %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx)
	
	add	$32, %rax		# next 4 doubles forward
	add	$32, %rbx		# next 4 doubles forward
	dec	%r9
	jnz	.Lvec_loop_B
	
.Lvec_done_B:
	# Scalar remainder for B
	mov	%r10, %rcx
	test	%rcx, %rcx
	jz	.Ldone_B_scalar
	
	# Compute scalar start pointers
	mov	%r11, %rax
	add	$32, %rax		# start of remainder (after vectors)
	shl	$3, %r15		# r15 was total vectors count * 8 bytes = offset
	
	# Actually recompute properly: rax = A + 1 + 4*n_vec*8
	lea	8(%rdx), %rax
	mov	%r9, %rbx
	shl	$3, %rbx		# n_vec * 8 (but we want 4*n_vec*8)
	lea	(%rax,%rbx,4), %rax	# A + 1 + 4*n_vec*8
	lea	8(%rcx), %rbx
	# Same for B
	mov	%rbx, %rdi
	shl	$3, %rbx
	lea	(%rdi,%rbx,4), %rbx	# B + 1 + 4*n_vec*8
	
	# Do scalar loop
	xor	%r15, %r15
.Lscalar_B:
	vmovsd	-8(%rax), %xmm0
	vaddsd	(%rax), %xmm0, %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vmulsd	.Lthirds(%rip), %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx)
	add	$8, %rax
	add	$8, %rbx
	dec	%rcx
	jnz	.Lscalar_B
	
.Ldone_B_scalar:
	
	# ========== Phase 2: A[i] = (B[i-1] + B[i] + B[i+1])/3 ==========
	# Reset counters
	mov	%r8, %r9
	shr	$2, %r9			# n_vec again
	mov	%r8, %r10
	and	$3, %r10		# remainder
	
	# Vectorized portion
	mov	%r12, %rax		# B_ptr unchanged from above (still points to start)
	mov	%r11, %rbx		# A_ptr
	
	# If n_vec > 0
	test	%r9, %r9
	jz	.Lvec_done_A
	
	mov	%r12, %rax
	mov	%r11, %rbx
.Lvec_loop_A:
	vmovupd	-8(%rax), %ymm0		# B[i-1]
	vmovupd	(%rax), %ymm1		# B[i]
	vmovupd	8(%rax), %ymm2		# B[i+1]
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	.Lthirds(%rip), %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx)
	
	add	$32, %rax
	add	$32, %rbx
	dec	%r9
	jnz	.Lvec_loop_A
	
.Lvec_done_A:
	# Scalar remainder for A
	mov	%rcx, %rcx		# preserve rcx = B (but we clobbered it earlier)
	
	# Recompute pointers for remainder
	lea	8(%rcx), %rax
	mov	%r8, %rbx
	shr	$2, %rbx
	shl	$3, %rbx
	lea	(%rax,%rbx,4), %rax	# B + 1 + 4*n_vec*8
	lea	8(%rdx), %rbx
	# rdx still holds A
	mov	%r8, %rdi
	shr	$2, %rdi
	shl	$3, %rdi
	lea	(%rbx,%rdi,4), %rbx	# A + 1 + 4*n_vec*8
	
	mov	%r10, %rcx
	test	%rcx, %rcx
	jz	.Ldone_A_scalar
	
.Lscalar_A:
	vmovsd	-8(%rax), %xmm0
	vaddsd	(%rax), %xmm0, %xmm0
	vaddsd	8(%rax), %xmm0, %xmm0
	vmulsd	.Lthirds(%rip), %xmm0, %xmm0
	vmovsd	%xmm0, (%rbx)
	add	$8, %rax
	add	$8, %rbx
	dec	%rcx
	jnz	.Lscalar_A
	
.Ldone_A_scalar:
	
	inc	%r14			# t++
	jmp	.Ltloop
	
.Ldone:
	# Restore callee-saved registers
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	
	.section .rodata
	.align 32
.Lthirds:
	.double 0.3333333333333333
	.double 0.3333333333333333
	.double 0.3333333333333333
	.double 0.3333333333333333
