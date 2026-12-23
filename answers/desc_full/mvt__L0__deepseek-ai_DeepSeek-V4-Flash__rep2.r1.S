	.globl mvt
	.text

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
	push	%rbp
	mov	%rsp, %rbp

	# Save callee-saved registers we plan to use
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r10		# r10 = n
	mov	%rsi, %r11		# r11 = x1
	mov	%rdx, %r12		# r12 = x2
	mov	%rcx, %r13		# r13 = y_1
	mov	%r8,  %r14		# r14 = y_2
	mov	%r9,  %r15		# r15 = A

	# ----- First loop: x1[i] += sum_j A[i*n + j] * y_1[j] -----
	# We process in chunks of 4 elements with AVX2.

	xor	%rax, %rax		# i = 0
.Lx1_loop_i:
	cmp	%r10, %rax
	jge	.Lx2_start

	# Base for row i: A + i*n
	mov	%rax, %rbx
	imul	%r10, %rbx		# rbx = i*n
	lea	(%r15,%rbx,8), %rbx   # rbx = &A[i*n]

	# Load initial x1[i]
	vmovsd	(%r11,%rax,8), %xmm0	# xmm0 = x1[i]

	# Inner loop over j, unroll 4 at a time
	xor	%rcx, %rcx		# j = 0
.Lx1_loop_j:
	# If j+4 <= n, process 4 at a time
	lea	4(%rcx), %rdx
	cmp	%r10, %rdx
	jg	.Lx1_scalar

	# Load y_1[j..j+3]
	vmovupd	(%r13,%rcx,8), %ymm1
	# Load A[i*n + j..j+3]
	vmovupd	(%rbx,%rcx,8), %ymm2
	# Multiply and add
	vmulpd	%ymm1, %ymm2, %ymm3
	# Accumulate in xmm0 (we'll reduce at end)
	# We'll use a separate accumulator and reduce later
	# For simplicity, we use a temporary and reduce with hadd
	vhaddpd	%ymm3, %ymm3, %ymm3
	vhaddpd	%ymm3, %ymm3, %ymm3
	vextractf128	$1, %ymm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	add	$4, %rcx
	jmp	.Lx1_loop_j

.Lx1_scalar:
	# Handle remaining scalar j values
	cmp	%r10, %rcx
	jge	.Lx1_done_j

.Lx1_scalar_loop:
	vmovsd	(%r13,%rcx,8), %xmm1
	vmovsd	(%rbx,%rcx,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	inc	%rcx
	cmp	%r10, %rcx
	jl	.Lx1_scalar_loop

.Lx1_done_j:
	vmovsd	%xmm0, (%r11,%rax,8)	# store back to x1[i]
	inc	%rax
	jmp	.Lx1_loop_i

.Lx2_start:

	# ----- Second loop: x2[i] += sum_j A[j*n + i] * y_2[j] -----

	xor	%rax, %rax		# i = 0
.Lx2_loop_i:
	cmp	%r10, %rax
	jge	.Ldone

	# Load initial x2[i]
	vmovsd	(%r12,%rax,8), %xmm0

	# Inner loop over j, process 4 at a time
	xor	%rcx, %rcx		# j = 0
.Lx2_loop_j:
	lea	4(%rcx), %rdx
	cmp	%r10, %rdx
	jg	.Lx2_scalar

	# Load y_2[j..j+3]
	vmovupd	(%r14,%rcx,8), %ymm1

	# Load A[(j+0)*n + i], A[(j+1)*n + i], A[(j+2)*n + i], A[(j+3)*n + i]
	# Prepare base pointer = A + (j*n + i)
	mov	%rcx, %rbx
	imul	%r10, %rbx		# rbx = j*n
	add	%rax, %rbx		# rbx = j*n + i
	lea	(%r15,%rbx,8), %rbx	# rbx = &A[j*n + i]

	# Load four doubles from strided addresses
	vmovsd	(%rbx), %xmm2			# A[j*n + i]
	vmovsd	(%rbx,%r10,8), %xmm3		# A[(j+1)*n + i]
	vmovsd	(%rbx,%r10,16), %xmm4		# A[(j+2)*n + i]
	vmovsd	(%rbx,%r10,24), %xmm5		# A[(j+3)*n + i]

	# Build ymm2 = [xmm2, xmm3, xmm4, xmm5]
	vinsertf128	$1, %xmm5, %xmm4, %ymm6	# ymm6 = [xmm4, xmm5] (low 128 = xmm4, high = xmm5)
	vinsertf128	$1, %xmm3, %xmm2, %ymm7	# ymm7 = [xmm2, xmm3]
	vperm2f128	$0x20, %ymm6, %ymm7, %ymm2	# ymm2 = [xmm2, xmm3, xmm4, xmm5]

	vmulpd	%ymm1, %ymm2, %ymm3
	vhaddpd	%ymm3, %ymm3, %ymm3
	vhaddpd	%ymm3, %ymm3, %ymm3
	vextractf128	$1, %ymm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	add	$4, %rcx
	jmp	.Lx2_loop_j

.Lx2_scalar:
	# Remaining scalar values
	cmp	%r10, %rcx
	jge	.Lx2_done_j

.Lx2_scalar_loop:
	mov	%rcx, %rbx
	imul	%r10, %rbx
	add	%rax, %rbx
	lea	(%r15,%rbx,8), %rbx
	vmovsd	(%r14,%rcx,8), %xmm1
	vmovsd	(%rbx), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	inc	%rcx
	cmp	%r10, %rcx
	jl	.Lx2_scalar_loop

.Lx2_done_j:
	vmovsd	%xmm0, (%r12,%rax,8)	# store back to x2[i]
	inc	%rax
	jmp	.Lx2_loop_i

.Ldone:
	# Restore callee-saved registers
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
