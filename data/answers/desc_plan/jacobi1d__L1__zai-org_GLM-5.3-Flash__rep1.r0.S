# jacobi1d(tsteps in rdi, n in rsi, A in rdx, B in rcx)
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Uses AVX/AVX2 (no AVX-512). No function calls.

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14

	# Fixed register assignment:
	#   r12 = source base pointer for current half-step (starts as A)
	#   r13 = destination base pointer for current half-step (starts as B)
	#   rbx = vector byte length of interior = ((n-2) & ~3) * 8
	#   r14 = byte offset of last interior element = (n-2)*8
	#   rdi = timestep countdown counter
	#   r8  = vector loop byte offset
	#   r9  = scalar tail loop byte offset
	#   r10 = half-step flag (0 = first half, 1 = second half)
	#   rax = temp for pointer swap
	#   ymm3 = broadcast 3.0
	mov	%rdx, %r12
	mov	%rcx, %r13

	# m = n - 2 (interior element count; n >= 3 so m >= 1)
	mov	%rsi, %rbx
	sub	$2, %rbx
	mov	%rbx, %r14
	shl	$3, %r14		# r14 = (n-2)*8, upper bound (inclusive) of scalar tail
	and	$-4, %rbx		# v = m & ~3  (elements covered by vector loop)
	shl	$3, %rbx		# rbx = v*8, vector loop bound in bytes

	# ymm3 = {3.0, 3.0, 3.0, 3.0}; its lower lane doubles as scalar 3.0
	vbroadcastsd	LC0(%rip), %ymm3

	# ---- timestep loop ------------------------------------------------
.Ltimestep:
	xor	%r10d, %r10d		# half-step 0: src = r12 (A), dst = r13 (B)

.Lhalf:
	# ---- vector loop: 4 interior elements per iteration ---------------
	# offset r8 = k*8 covers destination elements k+1..k+4.
	xor	%r8d, %r8d
.Lvec:
	cmp	%rbx, %r8
	jae	.Lvec_done
	vmovupd	(%r12,%r8), %ymm0		# src[k .. k+3]
	vmovupd	8(%r12,%r8), %ymm1		# src[k+1 .. k+4]
	vmovupd	16(%r12,%r8), %ymm2		# src[k+2 .. k+5]
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, 8(%r13,%r8)		# dst[k+1 .. k+4]
	add	$32, %r8
	jmp	.Lvec
.Lvec_done:

	# ---- scalar tail: interior elements v+1 .. n-2 --------------------
	# r9 = byte offset of destination element i; reads src[i-1..i+1].
	lea	8(%rbx), %r9
.Ltail:
	cmp	%r14, %r9
	ja	.Ltail_done
	vmovsd	-8(%r12,%r9), %xmm0		# src[i-1]
	vmovsd	(%r12,%r9), %xmm1		# src[i]
	vmovsd	8(%r12,%r9), %xmm2		# src[i+1]
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0		# xmm3 lane 0 == 3.0
	vmovsd	%xmm0, (%r13,%r9)		# dst[i]
	add	$8, %r9
	jmp	.Ltail
.Ltail_done:

	# ---- half-step control --------------------------------------------
	test	%r10, %r10
	jnz	.Lsecond_done
	# after first half-step: src/dst now B/A for the second update
	mov	%r12, %rax
	mov	%r13, %r12
	mov	%rax, %r13
	mov	$1, %r10d
	jmp	.Lhalf
.Lsecond_done:
	# swap back so r12 = A, r13 = B for the next timestep
	mov	%r12, %rax
	mov	%r13, %r12
	mov	%rax, %r13

	dec	%rdi
	jnz	.Ltimestep

	vzeroupper
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align	8
LC0:
	.double	3.0
