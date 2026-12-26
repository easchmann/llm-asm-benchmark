	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function

spark_shockdetect:
	# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
	# System V x86-64 calling convention:
	#   rdi = n (long)
	#   rsi = q (const double *)
	#   xmm0 = tiny (double)
	#   rdx = shock (long *)

	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r12       # n
	movq %rsi, %r13       # q
	movq %rdx, %r14       # shock
	movapd %xmm0, %xmm14  # tiny

	# Loop: for i from 0 to n-1
	movq $0, %rax
	cmpq $0, %r12
	je .Ldone

.Lloop:
	# i is in %rax
	# Cell j base address: q + 56*(j+1)
	# For cell i-1: j = i-1, so address = q + 56*i
	# For cell i:   j = i,   so address = q + 56*(i+1)
	# For cell i+1: j = i+1, so address = q + 56*(i+2)

	# Compute base addresses
	movq %r13, %rbx
	movq %rax, %rcx
	# 56*i
	leaq (%rcx, %rcx, 8), %r8   # 9*i
	# We need 56*i. Let's compute it differently.
	# 56*i = 7*8*i. Let's just multiply.
	movq %rax, %r8
	imulq $56, %r8               # r8 = 56*i
	addq %r13, %r8               # r8 = q + 56*i (base of cell i-1)
	addq $56, %rcx               # temp
	# Actually, let me redo this more carefully.

	# base_{i-1} = q + 56*i
	movq %rax, %rcx
	imulq $56, %rcx
	addq %r13, %rcx              # rcx = base of cell i-1

	# base_i = q + 56*(i+1) = rcx + 56
	addq $56, %rdx               # rdx = base of cell i
	# Wait, I'm using rdx. Let me use r15.
	# Let me redo register allocation.
	# rcx = base_{i-1}
	# r15 = base_i
	# rbx = base_{i+1}

	movq %rcx, %r15
	addq $56, %r15               # r15 = base_i
	movq %r15, %rbx
	addq $56, %rbx               # rbx = base_{i+1}

	# Now compute c[i-1], c[i], c[i+1]
	# c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny))

	# c[i-1]:
	movsd (%rcx), %xmm0          # rho[i-1]
	comisd %xmm14, %xmm0
	jb .Lc1_tiny
.Lc1_tiny:
	# If rho < tiny, use tiny
	cmovb %xmm14, %xmm0          # Hmm, need to be careful
	# Let me use a different approach
	movsd (%rcx), %xmm0
	comisd %xmm14, %xmm0
	jb .Lc1_use_tiny
	movapd %xmm0, %xmm1
	jmp .Lc1_done
.Lc1_use_tiny:
	movapd %xmm14, %xmm1
.Lc1_done:
	movsd 32(%rcx), %xmm2
	movsd 40(%rcx), %xmm3
	mulsd %xmm2, %xmm3
	divsd %xmm1, %xmm3
	sqrtsd %xmm3, %xmm3
	movapd %xmm3, %xmm15         # c[i-1]

	# c[i]:
	movsd (%r15), %xmm0
	comisd %xmm14, %xmm0
	jb .Lc2_use_tiny
	movapd %xmm0, %xmm1
	jmp .Lc2_done
.Lc2_use_tiny:
	movapd %xmm14, %xmm1
.Lc2_done:
	movsd 32(%r15), %xmm2
	movsd 40(%r15), %xmm3
	mulsd %xmm2, %xmm3
	divsd %xmm1, %xmm3
	sqrtsd %xmm3, %xmm3
	movapd %xmm3, %xmm12         # c[i]

	# c[i+1]:
	movsd (%rbx), %xmm0
	comisd %xmm14, %xmm0
	jb .Lc3_use_tiny
	movapd %xmm0, %xmm1
	jmp .Lc3_done
.Lc3_use_tiny:
	movapd %xmm14, %xmm1
.Lc3_done:
	movsd 32(%rbx), %xmm2
	movsd 40(%rbx), %xmm3
	mulsd %xmm2, %xmm3
	divsd %xmm1, %xmm3
	sqrtsd %xmm3, %xmm3
	movapd %xmm3, %xmm13         # c[i+1]

	# pmin = min(p[i-1], p[i], p[i+1])
	movsd 32(%rcx), %xmm0
	movsd 32(%r15), %xmm1
	minsd %xmm1, %xmm0
	movsd 32(%rbx), %xmm1
	minsd %xmm1, %xmm0
	movapd %xmm0, %xmm10         # pmin

	# cmin = min(c[i-1], c[i], c[i+1])
	movapd %xmm15, %xmm0
	movapd %xmm12, %xmm1
	minsd %xmm1, %xmm0
	movapd %xmm13, %xmm1
	minsd %xmm1, %xmm0
	movapd %xmm0, %xmm11         # cmin

	# div = 0.5 * (u[i+1] - u[i-1])
	movsd 8(%rcx), %xmm0         # u[i-1]
	movsd 8(%rbx), %xmm1         # u[i+1]
	subsd %xmm0, %xmm1
	movsd .LC0, %xmm2
	mulsd %xmm2, %xmm1
	movapd %xmm1, %xmm6         # div

	# grad = |0.5 * (p[i+1] - p[i-1])|
	movsd 32(%rcx), %xmm0        # p[i-1]
	movsd 32(%rbx), %xmm1        # p[i+1]
	subsd %xmm0, %xmm1
	movsd .LC0, %xmm2
	mulsd %xmm2, %xmm1
	andpd .LC1, %xmm1
	movapd %xmm1, %xmm7         # grad

	# Condition 1: grad >= 0.5 * pmin
	movapd %xmm10, %xmm0
	movsd .LC0, %xmm1
	mulsd %xmm1, %xmm0
	movapd %xmm7, %xmm1
	comisd %xmm0, %xmm1
	jb .Lnot_shock

	# Condition 2: -(0.1 * cmin) >= div
	movapd %xmm11, %xmm0
	movsd .LC2, %xmm1
	mulsd %xmm1, %xmm0
	# Negate: add 0.0
	movapd %xmm0, %xmm1
	andpd .LC3, %xmm1           # Flip sign bit
	addsd %xmm1, %xmm0
	movapd %xmm6, %xmm1
	comisd %xmm1, %xmm0
	jb .Lnot_shock

	# Both conditions true
	movq $1, (%r14, %rax, 8)
	jmp .Lnext

.Lnot_shock:
	movq $0, (%r14, %rax, 8)

.Lnext:
	incl %rax
	cmpq %r12, %rax
	jl .Lloop

.Ldone:
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	movq %rbp, %rsp
	popq %rbp
	ret

	.section .rodata
.LC0:
	.quad 4607182418800017408   # 0.5
.LC1:
	.quad 9223372036854775807   # 0x7FFFFFFFFFFFFFFF (abs mask)
.LC2:
	.quad 4594858097580049920   # 0.1
.LC3:
	.quad -9223372036854775808 # 0x8000000000000000 (sign flip)

	.section .text
	.size spark_shockdetect, .-spark_shockdetect
