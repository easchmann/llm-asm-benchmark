	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function

spark_shockdetect:
	# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
	# System V: 
	#   rdi = n
	#   rsi = q
	#   rdx = tiny (as xmm0? No, tiny is a double passed in rdx? Wait, double is 8 bytes, passed in memory or xmm?)
	#   Actually for System V x86-64, integer/pointer args are in registers. Floating point args are in XMM registers.
	#   So: rdi = n (long), rsi = q (pointer), rdx = shock (pointer)? Wait, let's re-read.
	#   Function signature: void spark_shockdetect(long n, const double *q, double tiny, long *shock)
	#   Order of params:
	#   1: long n -> rdi
	#   2: const double *q -> rsi
	#   3: double tiny -> xmm0
	#   4: long *shock -> rdx (since 3rd is floating point, it takes xmm0, and the 4th integer/pointer goes to rdx)
	#   Wait, let me double check System V ABI for mixed integer/float params.
	#   The first 8 integer/pointer args go in: rdi, rsi, rdx, rcx, r8, r9, r10, r11
	#   The first 8 float args go in: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7
	#   They are separate. So:
	#   Param 1: n (long) -> rdi
	#   Param 2: q (pointer) -> rsi
	#   Param 3: tiny (double) -> xmm0
	#   Param 4: shock (pointer) -> rdx
	#   So: rdi=n, rsi=q, xmm0=tiny, rdx=shock.

	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %rbx
	pushq %rbx
	pushq %rbx
	pushq %rbx

	movq %rdi, %r12       # save n
	movq %rsi, %r13       # save q
	movq %rdx, %r14       # save shock pointer

	# Load tiny into an xmm register (xmm0 already has it, but let's keep it in xmm15 or similar for safety, or just use xmm0)
	# Actually, let's copy tiny to a dedicated register
	movsd (%rsp-8), (%rsp-8) # noop
	# Let's just use xmm0 for tiny throughout, or copy to xmm14
	movapd %xmm0, %xmm14   # save tiny in xmm14

	# Loop: for i from 0 to n-1
	movq $0, %rax
	# We need to compute c[j] for j = -1 to n first? Or compute on the fly?
	# c[j] depends only on cell j. We can compute it when needed.
	# For each i, we need:
	#   p[i-1], p[i], p[i+1]
	#   c[i-1], c[i], c[i+1]
	#   u[i-1], u[i+1]
	# Cell j starts at q + 7*(j+1)*8 bytes = q + 56*(j+1)
	# density at offset 0, u at offset 8, p at offset 32, gamma at offset 40

	# Let's precompute c values for cells -1 to n? That's n+2 cells.
	# Or compute on the fly. Let's compute on the fly for simplicity.

	# We'll iterate i = 0 to n-1
	movq %r12, %rcx   # rcx = n
	cmpq $0, %rcx
	je .Ldone

.Lloop:
	# i is in %rax
	# Compute addresses for cells i-1, i, i+1
	# Cell j base address: q + 56*(j+1)
	# For i-1: q + 56*i
	# For i:   q + 56*(i+1)
	# For i+1: q + 56*(i+2)

	movq %r13, %rbx   # rbx = q
	movq %rax, %r8    # r8 = i
	# base_i-1 = q + 56*i
	# base_i = q + 56*(i+1)
	# base_i+1 = q + 56*(i+2)

	# Load values for cell i-1
	leaq (%rbx, %r8, 56), %r9   # r9 = base of cell i-1 (since 56*i)
	# density[i-1] at r9 + 0
	# u[i-1] at r9 + 8
	# p[i-1] at r9 + 32
	# gamma[i-1] at r9 + 40

	# Load values for cell i
	leaq (%rbx, %r8, 56, 56), %r10  # r10 = base of cell i (56*i + 56)
	# density[i] at r10 + 0
	# u[i] at r10 + 8 (not needed directly)
	# p[i] at r10 + 32
	# gamma[i] at r10 + 40

	# Load values for cell i+1
	leaq (%rbx, %r8, 56, 112), %r11  # r11 = base of cell i+1 (56*i + 112)
	# density[i+1] at r11 + 0
	# u[i+1] at r11 + 8
	# p[i+1] at r11 + 32
	# gamma[i+1] at r11 + 40

	# Compute c[i-1], c[i], c[i+1]
	# c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny))

	# First, compute max(rho[j], tiny) for each j

	# c[i-1]:
	movsd (%r9), %xmm0       # rho[i-1]
	comisd %xmm14, %xmm0     # compare rho[i-1] with tiny
	jb .Lc1_gt
	movapd %xmm0, %xmm1     # rho < tiny, so max = tiny
	jmp .Lc1_done
.Lc1_gt:
	# rho >= tiny, max = rho
	movsd (%r9), %xmm1
.Lc1_done:
	# Now compute gamma[i-1] * p[i-1] / max(rho[i-1], tiny)
	movsd 32(%r9), %xmm2     # p[i-1]
	movsd 40(%r9), %xmm3     # gamma[i-1]
	mulsd %xmm2, %xmm3       # gamma * p
	divsd %xmm1, %xmm3       # (gamma*p) / max_rho
	sqrtsd %xmm3, %xmm3      # c[i-1]
	movapd %xmm3, %xmm15     # save c[i-1] in xmm15

	# c[i]:
	movsd (%r10), %xmm0      # rho[i]
	comisd %xmm14, %xmm0
	jb .Lc2_gt
	movapd %xmm0, %xmm1
	jmp .Lc2_done
.Lc2_gt:
	movsd (%r10), %xmm1
.Lc2_done:
	movsd 32(%r10), %xmm2    # p[i]
	movsd 40(%r10), %xmm3    # gamma[i]
	mulsd %xmm2, %xmm3
	divsd %xmm1, %xmm3
	sqrtsd %xmm3, %xmm3
	movapd %xmm3, %xmm12     # save c[i] in xmm12

	# c[i+1]:
	movsd (%r11), %xmm0      # rho[i+1]
	comisd %xmm14, %xmm0
	jb .Lc3_gt
	movapd %xmm0, %xmm1
	jmp .Lc3_done
.Lc3_gt:
	movsd (%r11), %xmm1
.Lc3_done:
	movsd 32(%r11), %xmm2    # p[i+1]
	movsd 40(%r11), %xmm3    # gamma[i+1]
	mulsd %xmm2, %xmm3
	divsd %xmm1, %xmm3
	sqrtsd %xmm3, %xmm3
	movapd %xmm3, %xmm13     # save c[i+1] in xmm13

	# pmin = min(p[i-1], p[i], p[i+1])
	movsd 32(%r9), %xmm0     # p[i-1]
	movsd 32(%r10), %xmm1    # p[i]
	minsd %xmm1, %xmm0       # min(p[i-1], p[i])
	movsd 32(%r11), %xmm1    # p[i+1]
	minsd %xmm1, %xmm0       # pmin
	movapd %xmm0, %xmm10     # save pmin

	# cmin = min(c[i-1], c[i], c[i+1])
	movapd %xmm15, %xmm0     # c[i-1]
	movapd %xmm12, %xmm1     # c[i]
	minsd %xmm1, %xmm0       # min(c[i-1], c[i])
	movapd %xmm13, %xmm1     # c[i+1]
	minsd %xmm1, %xmm0       # cmin
	movapd %xmm0, %xmm11     # save cmin

	# div = 0.5 * (u[i+1] - u[i-1])
	movsd 8(%r9), %xmm0      # u[i-1]
	movsd 8(%r11), %xmm1     # u[i+1]
	subsd %xmm0, %xmm1       # u[i+1] - u[i-1]
	movsd .LC0, %xmm2        # 0.5
	mulsd %xmm2, %xmm1       # div
	movapd %xmm1, %xmm6      # save div

	# grad = |0.5 * (p[i+1] - p[i-1])|
	movsd 32(%r9), %xmm0     # p[i-1]
	movsd 32(%r11), %xmm1    # p[i+1]
	subsd %xmm0, %xmm1       # p[i+1] - p[i-1]
	movsd .LC0, %xmm2        # 0.5
	mulsd %xmm2, %xmm1       # 0.5 * (p[i+1] - p[i-1])
	# absolute value
	andpd .LC1, %xmm1         # mask out sign bit
	movapd %xmm1, %xmm7      # save grad

	# Check conditions:
	# Condition 1: grad >= 0.5 * pmin
	# Condition 2: -(0.1 * cmin) >= div

	# 0.5 * pmin
	movapd %xmm10, %xmm0     # pmin
	movsd .LC0, %xmm1        # 0.5
	mulsd %xmm1, %xmm0       # 0.5 * pmin
	# grad >= 0.5*pmin?
	movapd %xmm7, %xmm1      # grad
	comisd %xmm0, %xmm1
	jb .Lnot_shock

	# Condition 2: -(0.1 * cmin) >= div
	# 0.1 * cmin
	movapd %xmm11, %xmm0     # cmin
	movsd .LC2, %xmm1        # 0.1
	mulsd %xmm1, %xmm0       # 0.1 * cmin
	# negate
	xorpd %xmm1, %xmm1
	addsd %xmm1, %xmm0       # -0.1 * cmin
	# Check if (-0.1*cmin) >= div
	movapd %xmm6, %xmm1      # div
	comisd %xmm1, %xmm0
	jb .Lnot_shock

	# Both conditions true, shock[i] = 1
	movq $1, (%r14, %rax, 8)
	jmp .Lnext

.Lnot_shock:
	movq $0, (%r14, %rax, 8)

.Lnext:
	incl %rax
	cmpq %r12, %rax
	jl .Lloop

.Ldone:
	popl %rbx
	popl %rbx
	popl %rbx
	popl %rbx
	popl %rbx
	movq %rbp, %rsp
	popq %rbp
	ret

	.section .rodata
.LC0:
	#.double 0.5
	.quad 4607182418800017408   # 0.5
.LC1:
	# mask for absolute value: 0x7FFFFFFFFFFFFFFF
	.quad 9223372036854775807
.LC2:
	#.double 0.1
	.quad 4594858097580049920   # 0.1

	.section .text
	.size spark_shockdetect, .-spark_shockdetect

