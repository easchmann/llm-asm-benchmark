# spark_rkupdate for x86-64 Linux, System V ABI, GNU as (AT&T syntax).
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# Register use on entry:
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
#   xmm5 = smalldens, xmm6 = smalle
#
# Loop-invariant registers:
#   xmm7  = dt/dx
#   xmm2..xmm6 as above
# Per-cell pointers:
#   r10 = s0 + 48*i, r11 = s + 48*i, rax = flux + 40*i
#   r8  = i
#
# Results of W[k] are kept in xmm8..xmm12.
# All values of the cell are read before s[i] is written.
#
# max(a, b) is implemented as (a > b) ? a : b, which matches maxsd with the
# first operand as the destination.

	.section .rodata
	.align 8
.LChalf:
	.double 0.5

	.text
	.globl spark_rkupdate
	.type spark_rkupdate, @function
spark_rkupdate:
	test	%rdi, %rdi
	jle	.Ldone

	# xmm7 = dt/dx
	divsd	%xmm1, %xmm0
	movapd	%xmm0, %xmm7

	xor	%r8d, %r8d
	mov	%rsi, %r10
	mov	%rdx, %r11
	mov	%rcx, %rax

.Lloop:
	# ---- W0 ----
	movsd	(%r10), %xmm13          # rho0
	mulsd	%xmm2, %xmm13           # c1*U0[0]
	movsd	(%r11), %xmm14          # rho
	mulsd	%xmm3, %xmm14           # c2*Us[0]
	addsd	%xmm14, %xmm13
	movsd	(%rax), %xmm15          # fL[0]
	subsd	40(%rax), %xmm15        # fL[0] - fR[0]  (== -(fR-fL))
	mulsd	%xmm7, %xmm15           # dtdx * (fL-fR)
	mulsd	%xmm4, %xmm15           # c3 * ...
	addsd	%xmm15, %xmm13
	movapd	%xmm13, %xmm8           # W0

	# ---- W1 ----
	movsd	(%r10), %xmm13
	mulsd	8(%r10), %xmm13         # rho0*vx0
	mulsd	%xmm2, %xmm13
	movsd	(%r11), %xmm14
	mulsd	8(%r11), %xmm14         # rho*vx
	mulsd	%xmm3, %xmm14
	addsd	%xmm14, %xmm13
	movsd	8(%rax), %xmm15
	subsd	48(%rax), %xmm15
	mulsd	%xmm7, %xmm15
	mulsd	%xmm4, %xmm15
	addsd	%xmm15, %xmm13
	movapd	%xmm13, %xmm9           # W1

	# ---- W2 ----
	movsd	(%r10), %xmm13
	mulsd	16(%r10), %xmm13        # rho0*vy0
	mulsd	%xmm2, %xmm13
	movsd	(%r11), %xmm14
	mulsd	16(%r11), %xmm14        # rho*vy
	mulsd	%xmm3, %xmm14
	addsd	%xmm14, %xmm13
	movsd	16(%rax), %xmm15
	subsd	56(%rax), %xmm15
	mulsd	%xmm7, %xmm15
	mulsd	%xmm4, %xmm15
	addsd	%xmm15, %xmm13
	movapd	%xmm13, %xmm10          # W2

	# ---- W3 ----
	movsd	(%r10), %xmm13
	mulsd	24(%r10), %xmm13        # rho0*vz0
	mulsd	%xmm2, %xmm13
	movsd	(%r11), %xmm14
	mulsd	24(%r11), %xmm14        # rho*vz
	mulsd	%xmm3, %xmm14
	addsd	%xmm14, %xmm13
	movsd	24(%rax), %xmm15
	subsd	64(%rax), %xmm15
	mulsd	%xmm7, %xmm15
	mulsd	%xmm4, %xmm15
	addsd	%xmm15, %xmm13
	movapd	%xmm13, %xmm11          # W3

	# ---- W4 ----
	movsd	(%r10), %xmm13
	mulsd	32(%r10), %xmm13        # rho0*E0
	mulsd	%xmm2, %xmm13
	movsd	(%r11), %xmm14
	mulsd	32(%r11), %xmm14        # rho*E
	mulsd	%xmm3, %xmm14
	addsd	%xmm14, %xmm13
	movsd	32(%rax), %xmm15
	subsd	72(%rax), %xmm15
	mulsd	%xmm7, %xmm15
	mulsd	%xmm4, %xmm15
	addsd	%xmm15, %xmm13
	movapd	%xmm13, %xmm12          # W4

	# ---- rho' = max(W0, smalldens) in xmm13 ----
	movapd	%xmm8, %xmm13
	maxsd	%xmm5, %xmm13

	# ---- vx', vy', vz' ----
	movapd	%xmm9, %xmm14
	divsd	%xmm13, %xmm14          # vx' in xmm14
	movapd	%xmm10, %xmm15
	divsd	%xmm13, %xmm15          # vy' in xmm15
	movapd	%xmm11, %xmm0
	divsd	%xmm13, %xmm0           # vz' in xmm0

	# ---- E' = max(W4/rho', smalle) in xmm1 ----
	movapd	%xmm12, %xmm1
	divsd	%xmm13, %xmm1
	maxsd	%xmm6, %xmm1

	# ---- kinetic = 0.5*(vx^2 + vy^2 + vz^2) in xmm8 ----
	movapd	%xmm14, %xmm8
	mulsd	%xmm14, %xmm8           # vx^2
	movapd	%xmm15, %xmm9
	mulsd	%xmm15, %xmm9           # vy^2
	addsd	%xmm9, %xmm8
	movapd	%xmm0, %xmm9
	mulsd	%xmm0, %xmm9            # vz^2
	addsd	%xmm9, %xmm8
	mulsd	.LChalf(%rip), %xmm8    # 0.5 * sum

	# ---- e' = max(E' - kinetic, smalle) in xmm9 ----
	movapd	%xmm1, %xmm9
	subsd	%xmm8, %xmm9
	maxsd	%xmm6, %xmm9

	# ---- store s[i] ----
	movsd	%xmm13, 0(%r11)         # rho'
	movsd	%xmm14, 8(%r11)         # vx'
	movsd	%xmm15, 16(%r11)        # vy'
	movsd	%xmm0,  24(%r11)        # vz'
	movsd	%xmm1,  32(%r11)        # E'
	movsd	%xmm9,  40(%r11)        # e'

	# ---- advance ----
	add	$48, %r10
	add	$48, %r11
	add	$40, %rax
	inc	%r8
	cmp	%rdi, %r8
	jl	.Lloop

.Ldone:
	ret
	.size spark_rkupdate, .-spark_rkupdate

	.section .note.GNU-stack,"",@progbits
