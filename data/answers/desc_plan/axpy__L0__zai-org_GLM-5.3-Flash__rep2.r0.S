# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i]
# GNU assembler, AT&T syntax, System V AMD64 Linux
# Uses AVX (VEX, 256-bit) for the main loop, scalar VEX double ops for the tail.
# No callee-saved registers are used; no calls made.

	.text
	.globl axpy
	.type  axpy, @function
axpy:
	# Inputs: rdi = n, xmm0 = a, rsi = x, rdx = y
	movq	%rdi, %rax		# rax = n
	movq	%rax, %rcx		# rcx = n
	andq	$3, %rax		# rax = n % 4  (scalar remainder count: 0..3)
	shrq	$2, %rcx		# rcx = floor(n / 4)  (vector loop iteration count)
	testq	%rcx, %rcx
	jz	.Lscalartail

	salq	$2, %rcx		# rcx = bytes to advance pointers = 16 * (n/4) = 4*(n/4) elements * ... 
	negq	%rcx			# use rcx as negative byte offset running to zero
	addq	%rcx, %rsi		# rsi = x - 32*(n/4)
	addq	%rcx, %rdx		# rdx = y - 32*(n/4)
	vbroadcastsd %xmm0, %ymm0	# ymm0 = a broadcast to 4 double lanes

.Lvecloop:
	vmovupd	(%rsi,%rcx), %ymm2	# ymm2 = x[0..3] (unaligned)
	vmovupd	(%rdx,%rcx), %ymm1	# ymm1 = y[0..3] (unaligned)
	vmulpd	%ymm0, %ymm2, %ymm3	# ymm3 = a * x[0..3]
	vaddpd	%ymm1, %ymm3, %ymm3	# ymm3 = a * x[0..3] + y[0..3]
	vmovupd	%ymm3, (%rdx,%rcx)	# store y[0..3] (unaligned)
	addq	$32, %rcx
	jnz	.Lvecloop
	# pointers rsi/rdx now point at the first tail element

.Lscalartail:
	testq	%rax, %rax
	jz	.Ldone

.Lscloop:
	vmovsd	(%rsi), %xmm2		# xmm2 = x[i]
	vmovsd	(%rdx), %xmm1		# xmm1 = y[i]
	vmulsd	%xmm0, %xmm2, %xmm2	# xmm2 = a * x[i]
	vaddsd	%xmm1, %xmm2, %xmm2	# xmm2 = a * x[i] + y[i]
	vmovsd	%xmm2, (%rdx)		# y[i] = result
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rax
	jnz	.Lscloop

.Ldone:
	ret
	.size	axpy, .-axpy
	.section .note.GNU-stack,"",@progbits
