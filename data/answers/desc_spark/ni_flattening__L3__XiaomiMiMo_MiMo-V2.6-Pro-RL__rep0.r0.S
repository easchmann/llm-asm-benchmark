# ---------------------------------------------------------------------------
# void ni_flattening(long n, const double *q, double *flat);
#
# q  : q + 8*(7*(c+2) + v) holds value v of cell c   (cells -2 .. n+1)
#      v = 0 density, 1 vx, 2 vy, 3 vz, 4 P, 5 gamma, 6 internal energy
# flat: flat[i] is written for cell i, 0 <= i < n
#
# For each cell i:
#      d  = |P(i+1) - P(i-1)|
#      den= max(|P(i+2) - P(i-2)|, 1e-99)
#      b  = d / den
#      z  = d / (gamma(i) * P(i))
#      A  = clamp( (0.85 - b)/0.10 , 0 , 1 )
#      B  = min( (0.75 - z)/0.50 , 1 )
#      C  = min( max(A, B) , 1 )
#      flat[i] = ( vx(i+1) < vx(i) ) ? C : 1.0
#
# Implemented with 128-bit AVX scalar ops, one cell per iteration.
# System V ABI: rdi = n, rsi = q, rdx = flat.  No calls, no callee-saved
# registers used (only caller-saved GPRs and XMMs).
# ---------------------------------------------------------------------------

	.text
	.p2align 4
	.globl	ni_flattening
	.type	ni_flattening, @function
ni_flattening:
	testq	%rdi, %rdi			# n <= 0 -> nothing to do
	jle	.Ldone

	# constants (kept in registers for the whole loop)
	vmovsd	.LC_eps(%rip),  %xmm12		# 1e-99
	vmovsd	.LC_abs(%rip),  %xmm13		# 0x7fffffffffffffff (abs mask)
	vmovsd	.LC_one(%rip),  %xmm14		# 1.0
	vmovsd	.LC_half(%rip), %xmm15		# 0.50
	vmovsd	.LC_085(%rip),  %xmm9		# 0.85
	vmovsd	.LC_075(%rip),  %xmm10		# 0.75
	vmovsd	.LC_010(%rip),  %xmm11		# 0.10

	# rsi = &P(0) = q + 56*2 + 32 , then +56 per cell
	leaq	144(%rsi), %rsi
	movq	%rdx, %r8			# r8 = &flat[i]

	.p2align 4
.Lloop:
	# ---- loads -----------------------------------------------------------
	# relative to rsi = &P(i):
	#   -112 P(i-2)   -56 P(i-1)    0 P(i)    +56 P(i+1)  +112 P(i+2)
	#   +8 gamma(i)   -24 vx(i)     +32 vx(i+1)
	vmovsd	-112(%rsi), %xmm1	# P(i-2)
	vmovsd	 -56(%rsi), %xmm2	# P(i-1)
	vmovsd	   0(%rsi), %xmm3	# P(i)
	vmovsd	  56(%rsi), %xmm4	# P(i+1)
	vmovsd	 112(%rsi), %xmm5	# P(i+2)
	vmovsd	   8(%rsi), %xmm6	# gamma(i)
	vmovsd	 -24(%rsi), %xmm7	# vx(i)
	vmovsd	  32(%rsi), %xmm8	# vx(i+1)

	# ---- d = |P(i+1) - P(i-1)| ------------------------------------------
	vsubsd	%xmm2, %xmm4, %xmm4		# P(i+1) - P(i-1)
	vandpd	%xmm4, %xmm13, %xmm2		# xmm2 = d

	# ---- den = max(|P(i+2) - P(i-2)|, 1e-99) ----------------------------
	vsubsd	%xmm1, %xmm5, %xmm5		# P(i+2) - P(i-2)
	vandpd	%xmm5, %xmm13, %xmm5		# |...|
	vmaxsd	%xmm12, %xmm5, %xmm5		# max(den, 1e-99)

	# ---- b = d/den , z = d/(gamma*P) ------------------------------------
	vmulsd	%xmm3, %xmm6, %xmm6		# gamma(i) * P(i)
	vdivsd	%xmm6, %xmm2, %xmm1		# xmm1 = z     (xmm6 dead)
	vdivsd	%xmm5, %xmm2, %xmm3		# xmm3 = b     (xmm5, xmm2 dead)

	# ---- A = clamp((0.85 - b)/0.10, 0, 1) -------------------------------
	vsubsd	%xmm3, %xmm9,  %xmm4		# 0.85 - b
	vdivsd	%xmm11, %xmm4, %xmm4		# / 0.10
	vxorpd	%xmm0, %xmm0, %xmm0		# 0.0
	vmaxsd	%xmm0, %xmm4, %xmm4		# max(..., 0)
	vminsd	%xmm14, %xmm4, %xmm4		# min(..., 1)    xmm4 = A

	# ---- B = min((0.75 - z)/0.50, 1) ------------------------------------
	vsubsd	%xmm1, %xmm10, %xmm3		# 0.75 - z
	vdivsd	%xmm15, %xmm3, %xmm3		# / 0.50
	vminsd	%xmm14, %xmm3, %xmm3		# min(..., 1)    xmm3 = B

	# ---- C = min(max(A, B), 1) -----------------------------------------
	vmaxsd	%xmm3, %xmm4, %xmm4		# max(A, B)
	vminsd	%xmm14, %xmm4, %xmm4		# cap at 1       xmm4 = C

	# ---- select: vx(i+1) < vx(i) ? C : 1.0 ------------------------------
	vcmpltsd %xmm7, %xmm8, %xmm8		# mask = (vx(i+1) < vx(i))
	vandnpd	%xmm14, %xmm8, %xmm0		# ~mask & 1.0
	vandpd	%xmm8, %xmm4, %xmm4		#  mask & C
	vorpd	%xmm0, %xmm4, %xmm4		# result
	vmovsd	%xmm4, (%r8)

	# ---- next cell ------------------------------------------------------
	addq	$56, %rsi
	addq	$8, %r8
	decq	%rdi
	jnz	.Lloop

.Ldone:
	ret
	.size	ni_flattening, .-ni_flattening

	.section	.rodata
	.balign 8
.LC_abs:	.quad	0x7fffffffffffffff
.LC_eps:	.double	1.0e-99
.LC_one:	.double	1.0
.LC_half:	.double	0.5
.LC_085:	.double	0.85
.LC_075:	.double	0.75
.LC_010:	.double	0.1

	.section	.note.GNU-stack,"",@progbits
