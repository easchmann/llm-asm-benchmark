	.section .text
	.globl ni_flattening
	.type ni_flattening, @function

	.section .rodata
	.align 8
.LC_thr:
	.quad 0x3e062e42fefa39ef
.LC_one:
	.quad 0x3ff0000000000000
.LC_zero:
	.quad 0x0
.LC_085:
	.quad 0x3FE599999999999A
.LC_010:
	.quad 0x3F8999999999999A
.LC_075:
	.quad 0x3FE8000000000000
.LC_050:
	.quad 0x3FC0000000000000

	.section .text
ni_flattening:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r8
	push %r9

	mov %rsi, %r13      # r13 = q
	mov %rdx, %r14      # r14 = flat
	mov %rdi, %r15      # r15 = n
	xor %r12, %r12      # r12 = i = 0

	# Load constants
	movsd .LC_thr(%rip), %xmm15
	movsd .LC_one(%rip), %xmm14
	movsd .LC_zero(%rip), %xmm13
	movsd .LC_085(%rip), %xmm12
	movsd .LC_010(%rip), %xmm11
	movsd .LC_075(%rip), %xmm10
	movsd .LC_050(%rip), %xmm9

.Lloop:
	cmp %r15, %r12
	jge .Lend

	# Compute base offset: 7*i + 14
	leaq (%r12, %r12, 7), %rax
	leaq 14(%rax), %rax

	# Load pressures
	# Q(i-1, PRES) = q[7*(i+1)+5] = q[7i+12], base = 7i+14, offset = -2 doubles = -16 bytes
	movsd -16(%r13, %rax), %xmm0
	# Q(i+1, PRES) = q[7*(i+3)+5] = q[7i+26], offset = +12 doubles = +96 bytes
	movsd 96(%r13, %rax), %xmm1
	# Q(i-2, PRES) = q[7*i+5], offset = -9 doubles = -72 bytes
	movsd -72(%r13, %rax), %xmm2
	# Q(i+2, PRES) = q[7*(i+4)+5] = q[7i+33], offset = +19 doubles = +152 bytes
	movsd 152(%r13, %rax), %xmm3

	# dp = Q(i+1, PRES) - Q(i-1, PRES)
	subsd %xmm0, %xmm1

	# dp2 = Q(i+2, PRES) - Q(i-2, PRES)
	subsd %xmm2, %xmm3

	# dp = abs(dp)
	movapd %xmm1, %xmm5
	ucomisd %xmm13, %xmm1
	jge .Ldp_abs_ok
	movsd %xmm13, %xmm5
	subsd %xmm1, %xmm5
.Ldp_abs_ok:
	movsd %xmm5, %xmm1  # xmm1 = abs(dp)

	# dp2 = abs(dp2)
	movapd %xmm3, %xmm6
	ucomisd %xmm13, %xmm3
	jge .Ldp2_abs_ok
	movsd %xmm13, %xmm6
	subsd %xmm3, %xmm6
.Ldp2_abs_ok:
	movsd %xmm6, %xmm3  # xmm3 = abs(dp2)

	# denom = dp2 > 1e-99 ? dp2 : 1e-99
	ucomisd %xmm15, %xmm3
	jbe .Luse_thr_b
	movsd %xmm3, %xmm7
	jmp .Lb_div
.Luse_thr_b:
	movsd %xmm15, %xmm7
.Lb_div:
	# b = dp / denom
	divsd %xmm7, %xmm1    # xmm1 = b (abs_dp / denom)

	# z = dp / (Q(i, GAMC) * Q(i, PRES))
	# Q(i, GAMC) = q[7*(i+2)+6] = q[7i+20], offset = +6 doubles = +48 bytes
	movsd 48(%r13, %rax), %xmm8
	# Q(i, PRES) = q[7*(i+2)+5] = q[7i+19], offset = +5 doubles = +40 bytes
	movsd 40(%r13, %rax), %xmm7
	mulsd %xmm7, %xmm8    # xmm8 = GAMC * PRES
	divsd %xmm8, %xmm6     # xmm6 = z (abs_dp / (GAMC*PRES))

	# a = (0.85 - b) / 0.10
	movsd %xmm12, %xmm7
	subsd %xmm1, %xmm7     # xmm7 = 0.85 - b
	divsd %xmm11, %xmm7    # xmm7 = a

	# a = min(a, 1.0)
	minsd %xmm14, %xmm7
	# a = max(a, 0.0)
	maxsd %xmm13, %xmm7    # xmm7 = a

	# f = 1.0
	movsd %xmm14, %xmm8    # f = 1.0

	# if (Q(i+1, VELX) < Q(i, VELX))
	# Q(i, VELX) = q[7*(i+2)+1] = q[7i+15], offset = +1 double = +8 bytes
	movsd 8(%r13, %rax), %xmm10   # Q(i, VELX)
	# Q(i+1, VELX) = q[7*(i+3)+1] = q[7i+22], offset = +8 doubles = +64 bytes
	movsd 64(%r13, %rax), %xmm9   # Q(i+1, VELX)

	ucomisd %xmm10, %xmm9
	jnl .Lskip_if

	# fz = (0.75 - z) / 0.50
	movsd %xmm10, %xmm11
	subsd %xmm6, %xmm11    # xmm11 = 0.75 - z
	divsd %xmm9, %xmm11    # xmm11 = fz

	# fz = min(fz, 1.0)
	minsd %xmm14, %xmm11
	# f = max(a, fz)
	maxsd %xmm11, %xmm7
	movsd %xmm7, %xmm8     # f = max(a, fz)
	jmp .Lstore

.Lskip_if:
	# f remains 1.0

.Lstore:
	# flat[i] = min(f, 1.0)
	minsd %xmm14, %xmm8
	movsd %xmm8, 8*(%r14, %r12)

	incl %r12
	jmp .Lloop

.Lend:
	popl %r9
	popl %r8
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	popl %rbx
	pop %rbp
	ret

	.size ni_flattening, .-ni_flattening
