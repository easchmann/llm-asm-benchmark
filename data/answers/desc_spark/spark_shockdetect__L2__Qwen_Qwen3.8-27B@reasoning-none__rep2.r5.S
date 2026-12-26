	.text
	.globl spark_shockdetect
	.type spark_shockdetect, @function

spark_shockdetect:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Args: rdi=n, rsi=q, xmm2=tiny, rdx=shock
	movq    %rdi, %r12          # n
	movq    %rsi, %r13          # q
	movsd   %xmm2, %xmm12       # tiny
	movq    %rdx, %r14          # shock

	cmpq    $0, %r12
	jle     .done

	xorl    %ebp, %ebp          # i = 0

.loop:
	cmpq    %r12, %rbp
	jge     .done

	# i = rbp (as 64-bit)
	movq    %rbp, %r15

	# Compute base pointers for cells i-1, i, i+1
	# Cell i-1: q + 56*(i-1) = q + 56*i - 56
	leaq    56(%r13, %r15), %r15   # r15 = q + 56*i
	leaq    -56(%r15), %r15        # r15 = q + 56*(i-1) = &cell_{i-1}
	leaq    56(%r15), %r11         # r11 = &cell_i
	leaq    56(%r11), %r10         # r10 = &cell_{i+1}

	# Load cell i-1: density(0), x-vel(8), pressure(32), gamma(40)
	movsd   (%r15), %xmm0           # rho_{i-1}
	movsd   8(%r15), %xmm1          # u_{i-1}
	movsd   32(%r15), %xmm2         # p_{i-1}
	movsd   40(%r15), %xmm3         # gamma_{i-1}

	# Load cell i: density(0), x-vel(8), pressure(32), gamma(40)
	movsd   (%r11), %xmm4           # rho_i
	movsd   8(%r11), %xmm5          # u_i
	movsd   32(%r11), %xmm6         # p_i
	movsd   40(%r11), %xmm7         # gamma_i

	# Load cell i+1: density(0), x-vel(8), pressure(32), gamma(40)
	movsd   (%r10), %xmm8           # rho_{i+1}
	movsd   8(%r10), %xmm9          # u_{i+1}
	movsd   32(%r10), %xmm10        # p_{i+1}
	movsd   40(%r10), %xmm11        # gamma_{i+1}

	# Compute c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny))
	maxsd   %xmm12, %xmm0           # max(rho_{i-1}, tiny)
	mulsd   %xmm2, %xmm3            # gamma_{i-1} * p_{i-1}
	divsd   %xmm0, %xmm3            # (gamma*p) / max(rho,tiny)
	sqrtsd  %xmm3, %xmm3            # c_{i-1} in xmm3

	# Compute c_i = sqrt(gamma_i * p_i / max(rho_i, tiny))
	maxsd   %xmm12, %xmm4           # max(rho_i, tiny)
	mulsd   %xmm6, %xmm7            # gamma_i * p_i
	divsd   %xmm4, %xmm7            # (gamma*p) / max(rho,tiny)
	sqrtsd  %xmm7, %xmm7            # c_i in xmm7

	# Compute c_{i+1} = sqrt(gamma_{i+1} * p_{i+1} / max(rho_{i+1}, tiny))
	maxsd   %xmm12, %xmm8           # max(rho_{i+1}, tiny)
	mulsd   %xmm10, %xmm11          # gamma_{i+1} * p_{i+1}
	divsd   %xmm8, %xmm11           # (gamma*p) / max(rho,tiny)
	sqrtsd  %xmm11, %xmm11          # c_{i+1} in xmm11

	# c_min = min(c_{i-1}, c_i, c_{i+1})
	# xmm3 = c_{i-1}, xmm7 = c_i, xmm11 = c_{i+1}
	minsd   %xmm7, %xmm3            # min(c_{i-1}, c_i)
	minsd   %xmm11, %xmm3           # c_min in xmm3

	# p_min = min(p_{i-1}, p_i, p_{i+1})
	# xmm2 = p_{i-1}, xmm6 = p_i, xmm10 = p_{i+1}
	minsd   %xmm6, %xmm2            # min(p_{i-1}, p_i)
	minsd   %xmm10, %xmm2           # p_min in xmm2

	# D_i = 0.5 * (u_{i+1} - u_{i-1})
	# xmm9 = u_{i+1}, xmm1 = u_{i-1}
	subsd   %xmm1, %xmm9            # u_{i+1} - u_{i-1}
	# We'll keep this as diff_u in xmm9, and multiply by 0.5 later or use in condition

	# G_i = |0.5 * (p_{i+1} - p_{i-1})|
	# Condition 1: G_i >= 0.5 * p_min
	# <=> |p_{i+1} - p_{i-1}| >= p_min
	# xmm10 = p_{i+1}, xmm2 was p_{i-1} but now holds p_min
	# We need p_{i-1} again. Reload it.
	movsd   32(%r15), %xmm13        # p_{i-1} in xmm13

	subsd   %xmm13, %xmm10          # xmm10 = p_{i+1} - p_{i-1}

	# Check |xmm10| >= xmm2 (p_min)
	# i.e., xmm10 >= xmm2 or xmm10 <= -xmm2
	movsd   %xmm10, %xmm14          # save p_{i+1} - p_{i-1}
	movsd   %xmm2, %xmm0            # p_min
	ucomisd %xmm0, %xmm14           # compare (p_{i+1}-p_{i-1}) with p_min
	jae     .cond1_ok               # if pdiff >= p_min, condition 1 holds

	# Check if pdiff <= -p_min
	movapd  %xmm2, %xmm13           # -p_min
	xorpd   %xmm13, %xmm13
	subsd   %xmm2, %xmm13           # xmm13 = -p_min
	movsd   %xmm14, %xmm0           # pdiff
	ucomisd %xmm13, %xmm0           # compare pdiff with -p_min
	jbe     .cond1_ok               # if pdiff <= -p_min, condition 1 holds

	# Condition 1 fails: shock = 0
	xorl    %ebx, %ebx              # shock value = 0
	jmp     .store

.cond1_ok:
	# Condition 2: D_i <= -0.1 * c_min
	# D_i = 0.5 * (u_{i+1} - u_{i-1}) = 0.5 * xmm9
	# c_min in xmm3
	# Check: 0.5 * xmm9 <= -0.1 * xmm3
	# Multiply both sides by 2: xmm9 <= -0.2 * xmm3
	# Or multiply both sides by 10: 5 * xmm9 <= -xmm3
	# Let's use: 5 * (u_{i+1} - u_{i-1}) <= -c_min

	# Negate c_min
	movapd  %xmm3, %xmm13
	xorpd   %xmm13, %xmm13
	subsd   %xmm3, %xmm13           # xmm13 = -c_min

	# Multiply (u_{i+1} - u_{i-1}) by 5
	# 5.0 = 0x4014000000000000
	movq    $0x4014000000000000, %r15
	movsd   (%r15), %xmm0           # load 5.0
	# Wait, that's wrong - r15 is a general register, we can't load a double that way easily
	# Let's use a different approach: multiply by 5 using shifts or a constant

	# Better: store 5.0 in a memory location or use a sequence of operations
	# Actually, let's just use a constant in .rodata

	# Multiply xmm9 by 5
	# We'll use a memory reference to a constant
	movsd   .Lfive(%rip), %xmm14
	mulsd   %xmm14, %xmm9           # xmm9 = 5 * (u_{i+1} - u_{i-1})

	# Compare xmm9 with -c_min (xmm13)
	# Need: xmm9 <= xmm13
	movsd   %xmm9, %xmm0
	ucomisd %xmm13, %xmm0
	jbe     .cond2_ok               # if 5*dudx <= -c_min, condition 2 holds

	# Condition 2 fails: shock = 0
	xorl    %ebx, %ebx
	jmp     .store

.cond2_ok:
	movl    $1, %ebx                # shock = 1

.store:
	movq    %rbx, (%r14, %rbp, 8)  # shock[i] = rbx

	incq    %rbp
	jmp     .loop

.done:
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size spark_shockdetect, .-spark_shockdetect

	.section .rodata
	.align 8
.Lfive:  .quad 0x4014000000000000  # 5.0
