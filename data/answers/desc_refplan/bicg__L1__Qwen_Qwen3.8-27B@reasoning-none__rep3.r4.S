	.text
	.globl bicg
	.type bicg, @function

bicg:
	# System V calling convention arguments:
	#   %rdi = m
	#   %rsi = n
	#   %rdx = A
	#   %rcx = s
	#   %r8  = q
	#   %r9  = p
	#   8(%rsp) = r

	# Prologue: save arguments to callee-saved / spare registers
	movq	%rdi, %r11		# r11 = m
	movq	%rsi, %r14		# r14 = n
	movq	%rdx, %r12		# r12 = A (current row base)
	movq	%rcx, %r13		# r13 = s
	# %r8 = q, %r9 = p
	movq	8(%rsp), %r10	# r10 = r

	# Precompute m & -4 and m*8
	movq	%r11, %rax
	andq	$-4, %rax		# rax = m & -4
	movq	%rax, %r15		# r15 = m & -4 (vector count)
	movq	%r11, %rax
	shlq	$3, %rax		# rax = m * 8
	movq	%rax, %r16		# r16 = row stride in bytes

	# ---- Clear s[0..m-1] ----
	# Zero ymm0 for vector stores
	vxorps	%ymm0, %ymm0, %ymm0

	movq	%r13, %rdi		# rdi = s pointer
	movq	%r15, %rcx		# rcx = number of vector elements (m & -4)

	# Vector clear: while rcx >= 4
	cmpq	$4, %rcx
	jl	.Lclear_v_done
	jmp	.Lclear_v
.Lclear_v:
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rcx
	cmpq	$4, %rcx
	jl	.Lclear_v_done
	jmp	.Lclear_v
.Lclear_v_done:

	# Scalar tail: clear m % 4 elements
	movq	%r11, %rax
	subq	%r15, %rax		# rax = m % 4
	cmpq	$0, %rax
	je	.Lclear_s_done
	jmp	.Lclear_s_check
.Lclear_s:
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rax
.Lclear_s_check:
	jne	.Lclear_s
.Lclear_s_done:

	# ---- Main loop over rows ----
	cmpq	$1, %r14
	jl	.Ldone

.Lrow:
	# Broadcast r[i] into ymm3
	vbroadcastsd	(%r10), %ymm3

	# Zero dot-product accumulator
	vxorps	%ymm2, %ymm2, %ymm2

	# Vector part: groups of 4
	movq	%r15, %rax
	shrq	$2, %rax		# rax = number of 4-element groups
	cmpq	$1, %rax
	jl	.Lvec_done

	movq	%r12, %rdx		# rdx = A row pointer
	movq	%r9,  %rcx		# rcx = p pointer
	movq	%r13, %r11		# r11 = s pointer

	jmp	.Lvec_check
.Lvec:
	vmovupd	(%rdx), %ymm4		# ymm4 = A[j..j+3]
	vmovupd	(%rcx), %ymm5		# ymm5 = p[j..j+3]
	vmulps	%ymm5, %ymm4, %ymm4	# ymm4 = A * p
	vaddps	%ymm4, %ymm2, %ymm2	# ymm2 += A*p

	# s += A * r[i]
	vmulps	%ymm3, %ymm4, %ymm5	# ymm5 = r[i] * A
	vmovupd	(%r11), %ymm4		# ymm4 = s[j..j+3]
	vaddps	%ymm5, %ymm4, %ymm4	# ymm4 = s + r*A
	vmovupd	%ymm4, (%r11)		# store

	addq	$32, %rdx
	addq	$32, %rcx
	addq	$32, %r11
	decq	%rax
.Lvec_check:
	jne	.Lvec
.Lvec_done:

	# Reduce ymm2 to scalar
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm4, %xmm2, %xmm2
	movhlps	%xmm2, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2

	# Scalar tail: remaining (m % 4) elements
	movq	%r15, %rax
	cmpq	%r11, %rax
	je	.Lsc2_done
	jmp	.Lsc2_check
.Lsc2:
	vmovsd	(%rdx), %xmm4		# xmm4 = A[j]
	vmulsd	(%rcx), %xmm4, %xmm4	# xmm4 = A[j]*p[j]
	vaddsd	%xmm4, %xmm2, %xmm2	# xmm2 += A[j]*p[j]

	# s[j] += A[j]*r[i]
	vextractf128	$0, %ymm3, %xmm5	# xmm5 = r[i]
	vmulsd	%xmm5, %xmm4, %xmm5	# xmm5 = A[j]*r[i]
	vmovsd	(%r11), %xmm4		# xmm4 = s[j]
	vaddsd	%xmm5, %xmm4, %xmm4	# xmm4 = s[j] + A[j]*r[i]
	vmovsd	%xmm4, (%r11)		# store s[j]

	addq	$8, %rdx
	addq	$8, %rcx
	addq	$8, %r11
	decq	%rax
.Lsc2_check:
	jne	.Lsc2
.Lsc2_done:

	# Store q[i]
	vmovsd	%xmm2, (%r8)

	# Advance pointers
	addq	%r16, %r12		# A next row
	addq	$8, %r10		# r next
	addq	$8, %r8		# q next

	decq	%r14
	jne	.Lrow

.Ldone:
	vzeroupper
	ret

	.size bicg, .-bicg
