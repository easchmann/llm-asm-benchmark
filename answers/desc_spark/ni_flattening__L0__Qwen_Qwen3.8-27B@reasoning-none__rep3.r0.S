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
	# Q(i-1, PRES) = q[base - 24]
	movsd -24(%r13, %rax), %xmm0
	# Q(i+1, PRES) = q[base + 88]
	movsd 88(%r13, %rax), %xmm1
	# Q(i-2, PRES) = q[base - 80]
	movsd -80(%r13, %rax), %xmm2
	# Q(i+2, PRES) = q[base + 144]
	movsd 144(%r13, %rax), %xmm3

	# dp = Q(i+1, PRES) - Q(i-1, PRES)
	subsd %xmm0, %xmm1

	# dp2 = Q(i+2, PRES) - Q(i-2, PRES)
	subsd %xmm2, %xmm3

	# dp = abs(dp)
	movapd %xmm1, %xmm4
	movapd %xmm1, %xmm5
	ucomisd %xmm13, %xmm1
	jge .Ldp_abs
	movsd %xmm13, %xmm4
	subsd %xmm1, %xmm4
	movsd %xmm4, %xmm1
.Ldp_abs:
	movapd %xmm1, %xmm5  # save dp

	# dp2 = abs(dp2)
	movapd %xmm3, %xmm6
	ucomisd %xmm13, %xmm3
	jge .Ldp2_abs
	movsd %xmm13, %xmm6
	subsd %xmm3, %xmm6
	movsd %xmm6, %xmm3
.Ldp2_abs:
	movapd %xmm3, %xmm6  # save dp2

	# denom = dp2 > 1e-99 ? dp2 : 1e-99
	ucomisd %xmm15, %xmm3
	jbe .Luse_thr_b
	movsd %xmm3, %xmm7
	jmp .Lb_div
.Luse_thr_b:
	movsd %xmm15, %xmm7
.Lb_div:
	# b = dp / denom
	divsd %xmm7, %xmm5    # xmm5 = b

	# z = dp / (Q(i, GAMC) * Q(i, PRES))
	# Q(i, GAMC) = q[base + 40]
	movsd 40(%r13, %rax), %xmm8
	# Q(i, PRES) = q[base + 32]
	movsd 32(%r13, %rax), %xmm7
	mulsd %xmm7, %xmm8    # xmm8 = GAMC * PRES
	divsd %xmm8, %xmm6     # xmm6 = z (dp / (GAMC*PRES))

	# a = (0.85 - b) / 0.10
	movsd %xmm12, %xmm7
	subsd %xmm5, %xmm7     # xmm7 = 0.85 - b
	divsd %xmm11, %xmm7    # xmm7 = a

	# a = min(a, 1.0)
	minsd %xmm14, %xmm7
	# a = max(a, 0.0)
	maxsd %xmm13, %xmm7    # xmm7 = a

	# f = 1.0
	movsd %xmm14, %xmm8    # f = 1.0

	# if (Q(i+1, VELX) < Q(i, VELX))
	# Q(i+1, VELX) = q[base + 56]  (VELX=1, so offset = 7*(i+1+2)+1 = 7i+22, from base 7i+14 that's +8)
	# Wait: Q(i+1, VELX) offset = 7*(i+1+2)+1 = 7*(i+3)+1 = 7i+21+1 = 7i+22
	# base = 7i+14, so offset from base = 8
	movsd 8(%r13, %rax), %xmm9
	# Q(i, VELX) = q[base + 8]  (VELX=1, offset from base = 1*8 = 8)
	# Wait: Q(i, VELX) offset = 7*(i+2)+1 = 7i+14+1 = 7i+15, from base 7i+14 that's +1... 
	# No: 7i+15 - (7i+14) = 1, so offset is 1*8 = 8 bytes
	movsd 8(%r13, %rax), %xmm10
	# Hmm, that's the same! Let me recheck.
	# Q(i, v) = q[7*(i+2)+v]
	# Q(i, VELX) = q[7*(i+2)+1] = q[7i+15]
	# base = 7i+14, so Q(i,VELX) is at base + 1 double = base + 8 bytes
	# Q(i+1, VELX) = q[7*(i+1+2)+1] = q[7*(i+3)+1] = q[7i+22]
	# Q(i+1,VELX) is at base + (22-14) = base + 8 doubles = base + 64 bytes
	
	movsd 64(%r13, %rax), %xmm9   # Q(i+1, VELX)
	# Already loaded Q(i, VELX) in xmm10 as base+8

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
	movsd %xmm8, %xmm11
	minsd %xmm14, %xmm11
	movsd %xmm11, 8*(%r14, %r12)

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
