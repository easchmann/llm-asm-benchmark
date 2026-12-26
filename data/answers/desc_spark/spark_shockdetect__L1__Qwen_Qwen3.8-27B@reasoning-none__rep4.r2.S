	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function

spark_shockdetect:
	# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
	# rdi = n
	# rsi = q
	# xmm0 = tiny
	# rdx = shock

	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rsp, %rbp

	# Save arguments
	movq %rdi, %rbx       # rbx = n
	movq %rsi, %r12       # r12 = q
	movq %rdx, %r13       # r13 = shock
	movsd %xmm0, %xmm1    # xmm1 = tiny

	# Align stack to 32 bytes
	andq $-32, %rsp

	# Compute size for c array: (n+2)*8 bytes, aligned to 32
	movq %rbx, %r14
	addq $2, %r14         # r14 = n + 2
	movq %r14, %r15
	salq $3, %r15         # r15 = (n+2)*8
	# Align to 32: (r15 + 31) & ~31
	leaq 31(%r15), %r15
	andq $-32, %r15
	subq %r15, %rsp       # allocate space, rsp points to c array

	# c[j] for j=-1..n is stored at rsp + (j+1)*8
	# c[-1] at rsp, c[0] at rsp+8, ..., c[n] at rsp+(n+1)*8

	# Compute c[j] for j = -1 to n
	# k = j+1, so k goes from 0 to n+1
	movq $0, %r14         # r14 = k
	movq %rbx, %r15       # r15 = n (for loop bound)
	addq $2, %r15         # r15 = n + 2

.Lc_compute:
	# Load rho, p, gamma for cell k
	# q + k*56
	movq %r12, %rax
	movq %r14, %rcx
	imulq $56, %rcx
	addq %rax, %rcx       # rcx = q + k*56

	movsd (%rcx), %xmm2       # rho
	movsd 32(%rcx), %xmm3     # p
	movsd 40(%rcx), %xmm4     # gamma

	# tiny is in xmm1
	# c = sqrt(gamma * p / max(rho, tiny))
	maxsd %xmm1, %xmm2        # xmm2 = max(rho, tiny)
	mulsd %xmm3, %xmm4        # xmm4 = gamma * p
	divsd %xmm2, %xmm4        # xmm4 = gamma * p / max(rho, tiny)
	sqrtsd %xmm4, %xmm4       # xmm4 = c

	# Store c[k-1] at rsp + k*8
	movq %r14, %rcx
	salq $3, %rcx
	addq %rsp, %rcx
	movsd %xmm4, (%rcx)

	incq %r14
	decq %r15
	jnz .Lc_compute

	# Now compute shock detection
	movq $0, %r14
	movq %rbx, %r15         # r15 = n, loop count

.Lshock_compute:
	# i = r14
	# c[i-1] at rsp + i*8, c[i] at rsp+(i+1)*8, c[i+1] at rsp+(i+2)*8
	movq %r14, %rcx
	salq $3, %rcx
	addq %rsp, %rcx
	movsd (%rcx), %xmm2
	movsd 8(%rcx), %xmm3
	movsd 16(%rcx), %xmm4

	minsd %xmm3, %xmm2
	minsd %xmm4, %xmm2     # xmm2 = cmin

	# Load p and u values
	# Cell i-1 is at offset (i-1)*56 = i*56 - 56
	# Cell i is at offset i*56
	# Cell i+1 is at offset (i+1)*56 = i*56 + 56
	movq %r14, %rcx
	imulq $56, %rcx
	addq %r12, %rcx
	# rcx = q + i*56
	# So cell i-1 is at rcx - 56, cell i at rcx, cell i+1 at rcx + 56

	# p[i-1] is at (rcx - 56) + 32 = rcx - 24
	# p[i] is at rcx + 32
	# p[i+1] is at (rcx + 56) + 32 = rcx + 88
	# u[i-1] is at (rcx - 56) + 8 = rcx - 48
	# u[i+1] is at (rcx + 56) + 8 = rcx + 64

	movsd -24(%rcx), %xmm5     # p[i-1]
	movsd 32(%rcx), %xmm6      # p[i]
	movsd 88(%rcx), %xmm7      # p[i+1]
	movsd -48(%rcx), %xmm8     # u[i-1]
	movsd 64(%rcx), %xmm9      # u[i+1]

	minsd %xmm6, %xmm5
	minsd %xmm7, %xmm5     # xmm5 = pmin

	# div = 0.5 * (u[i+1] - u[i-1])
	subsd %xmm8, %xmm9
	movsd .LC0, %xmm10
	mulsd %xmm9, %xmm10    # xmm10 = div

	# grad = |0.5 * (p[i+1] - p[i-1])|
	subsd %xmm5, %xmm7     # Wait, xmm5 is pmin now. We need to reload p[i-1].
	# Let's reload properly. We saved p[i-1] in xmm5 earlier but overwrote it.
	# Let me restructure to avoid this.
	# Actually, I'll just reload p[i-1] for the grad calculation.
	# But we already destroyed xmm5. Let me reload from memory.
	movsd -24(%rcx), %xmm11   # p[i-1] again
	subsd %xmm11, %xmm7      # xmm7 = p[i+1] - p[i-1]
	movsd .LC0, %xmm12
	mulsd %xmm7, %xmm12      # xmm12 = 0.5*(p[i+1]-p[i-1])
	andpd .LC1, %xmm12       # xmm12 = |grad|

	# Check grad >= 0.5 * pmin
	movsd .LC0, %xmm13
	mulsd %xmm5, %xmm13      # xmm13 = 0.5 * pmin
	ucomisd %xmm13, %xmm12
	jb .Lshock_zero

	# Check -(0.1 * cmin) >= div
	movsd .LC2, %xmm14
	mulsd %xmm2, %xmm14      # xmm14 = 0.1 * cmin
	movsd .LC3, %xmm15
	mulsd %xmm14, %xmm15     # xmm15 = -0.1 * cmin
	ucomisd %xmm10, %xmm15
	jb .Lshock_zero

	movq $1, %rax
	movq %r14, %rcx
	salq $3, %rcx
	addq %r13, %rcx
	movq %rax, (%rcx)
	jmp .Lshock_next

.Lshock_zero:
	movq $0, %rax
	movq %r14, %rcx
	salq $3, %rcx
	addq %r13, %rcx
	movq %rax, (%rcx)

.Lshock_next:
	incq %r14
	decq %r15
	jnz .Lshock_compute

	leave
	ret

	.align 8
.LC0:
	.double 0.5
	.align 8
.LC1:
	.long 0
	.long 0
	.long 0
	.long 2147483647
	.align 8
.LC2:
	.double 0.1
	.align 8
.LC3:
	.double -1.0

	.size spark_shockdetect, .-spark_shockdetect
