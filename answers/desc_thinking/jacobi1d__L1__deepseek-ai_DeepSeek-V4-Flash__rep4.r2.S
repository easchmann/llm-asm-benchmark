	.globl jacobi1d
	.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# r8 = n-2 (number of interior points)
	mov	%rsi, %r8
	sub	$2, %r8

	# r9 = number of full AVX2 vectors (each processes 4 doubles)
	mov	%r8, %r9
	shr	$2, %r9

	# r10 = scalar remainder (0..3)
	mov	%r8, %r10
	and	$3, %r10

	# r13 = tsteps, r14 = t counter
	mov	%rdi, %r13
	xor	%r14, %r14

	# r11 = A+1, r12 = B+1 (interior starts)
	lea	8(%rdx), %r11
	lea	8(%rcx), %r12

.Ltloop:
	cmp	%r13, %r14
	jge	.Ldone

	# ---------- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ----------
	# Vectorised part
	test	%r9, %r9
	jz	.Lvec_done_B
	mov	%r11, %rax
	mov	%r12, %rbx
	mov	%r9, %r15
.Lvec_loop_B:
	vmovupd	-8(%rax), %ymm0
	vmovupd	(%rax), %ymm1
	vmovupd	8(%rax), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	.Lthirds(%rip), %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx)
	add	$32, %rax
	add	$32, %rbx
	dec	%r15
	jnz	.Lvec_loop_B
.Lvec_done_B:

	# Scalar remainder for B
	test	%r10, %r10
	jz	.Ldone_B_scalar
	# compute A+1+4*n_vec*8, B+1+4*n_vec*8
	# using shift instead of lea with scale 32
	mov	%r9, %rax
	shl	$5, %rax          # rax = 32*n_vec
	add	%r11, %rax        # rax = A+1+4*n_vec*8
	mov	%r9, %rbx
	shl	$5, %rbx          # rbx = 32*n_vec
	add	%r12, %rbx        # rbx = B+1+4*n_vec*8
	mov	%r10, %rcx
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

	# ---------- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ----------
	# Vectorised part
	test	%r9, %r9
	jz	.Lvec_done_A
	mov	%r12, %rax
	mov	%r11, %rbx
	mov	%r9, %r15
.Lvec_loop_A:
	vmovupd	-8(%rax), %ymm0
	vmovupd	(%rax), %ymm1
	vmovupd	8(%rax), %ymm2
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	.Lthirds(%rip), %ymm0, %ymm0
	vmovupd	%ymm0, (%rbx)
	add	$32, %rax
	add	$32, %rbx
	dec	%r15
	jnz	.Lvec_loop_A
.Lvec_done_A:

	# Scalar remainder for A
	test	%r10, %r10
	jz	.Ldone_A_scalar
	# compute B+1+4*n_vec*8, A+1+4*n_vec*8
	mov	%r9, %rax
	shl	$5, %rax          # rax = 32*n_vec
	add	%r12, %rax        # rax = B+1+4*n_vec*8
	mov	%r9, %rbx
	shl	$5, %rbx          # rbx = 32*n_vec
	add	%r11, %rbx        # rbx = A+1+4*n_vec*8
	mov	%r10, %rcx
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

	inc	%r14
	jmp	.Ltloop

.Ldone:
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
