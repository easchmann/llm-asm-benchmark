	.text
	.globl ni_flattening
	.type ni_flattening, @function

	.section .rodata
	.align 8
.Lone_d:
	.long 1
	.align 8
	.Leps_d:
	.long 99
	.align 8
	.Lneg_inf:
	.long 0xff80000000000000

	# double constants
	.align 8
	.Lone_f:
	.quad 1.0
	.align 8
	.Lzero_f:
	.quad 0.0
	.align 8
	.Leps:
	.quad 1e-99
	.align 8
	.Lten:
	.quad 10.0
	.align 8
	.Leightfive:
	.quad 8.5
	.align 8
	.Ltwo:
	.quad 2.0
	.align 8
	.Lone_point_five:
	.quad 1.5
	.align 8
	.Labs_mask:
	.quad 0x7FFFFFFFFFFFFFFF
	.align 8
	.Lfiveteen:
	.quad 15.0
	.align 8
	.Lneg_inf_d:
	.quad -inf
	.align 8
	.Linf_d:
	.quad inf

	.text
ni_flattening:
	# System V: rdi = n, rsi = q, rdx = flat
	movq %rdi, %r8      # r8 = n
	movq %rsi, %r9      # r9 = q
	movq %rdx, %r10     # r10 = flat

	movq $0, %rax       # i = 0

.Lloop_test:
	cmpq %r8, %rax
	jge .Lloop_end

	# Compute base byte offset: 56 * i (where i is in rax)
	movq %rax, %rcx
	imulq $56, %rcx     # rcx = 56 * i

	# Load required values from q
	# Offsets (in bytes) from q base + 56*i:
	#   p_{i-2} = q[7*i + 4]       -> offset 8*(7*i+4)   = 56*i + 32
	#   p_{i-1} = q[7*(i+1) + 4]   -> offset 8*(7*i+11)  = 56*i + 88
	#   p_i     = q[7*(i+2) + 4]   -> offset 8*(7*i+18)  = 56*i + 144
	#   gamma_i = q[7*(i+2) + 5]   -> offset 8*(7*i+19)  = 56*i + 152
	#   vx_i    = q[7*(i+2) + 1]   -> offset 8*(7*i+15)  = 56*i + 120
	#   p_{i+1} = q[7*(i+3) + 4]   -> offset 8*(7*i+25)  = 56*i + 200
	#   vx_{i+1}= q[7*(i+3) + 1]   -> offset 8*(7*i+22)  = 56*i + 176
	#   p_{i+2} = q[7*(i+4) + 4]   -> offset 8*(7*i+32)  = 56*i + 256

	movsd 32(%r9,%rcx),  %xmm0   # p_{i-2}
	movsd 88(%r9,%rcx),  %xmm1   # p_{i-1}
	movsd 144(%r9,%rcx), %xmm2   # p_i
	movsd 152(%r9,%rcx), %xmm3   # gamma_i
	movsd 120(%r9,%rcx), %xmm4   # vx_i
	movsd 200(%r9,%rcx), %xmm5   # p_{i+1}
	movsd 176(%r9,%rcx), %xmm6   # vx_{i+1}
	movsd 256(%r9,%rcx), %xmm7   # p_{i+2}

	# Load the abs mask once
	movsd .Labs_mask(%rip), %xmm8

	# Compute d = |p_{i+1} - p_{i-1}|
	movsd %xmm5, %xmm9
	subsd %xmm1, %xmm9          # xmm9 = p_{i+1} - p_{i-1}
	andpd %xmm8, %xmm9          # xmm9 = d = |p_{i+1} - p_{i-1}|

	# Compute denom_raw = |p_{i+2} - p_{i-2}|
	movsd %xmm7, %xmm10
	subsd %xmm0, %xmm10         # xmm10 = p_{i+2} - p_{i-2}
	andpd %xmm8, %xmm10         # xmm10 = |p_{i+2} - p_{i-2}|

	# denom = max(|p_{i+2} - p_{i-2}|, 1e-99)
	movsd .Leps(%rip), %xmm11
	comisd %xmm10, %xmm11       # compare eps with |p_{i+2}-p_{i-2}|
	jbe .Ldenom_ok              # if eps <= |...|, then |...| >= eps, use |...|
	# else eps > |...|, use eps
.Ldenom_ok:
	# xmm11 = denom (either eps or |p_{i+2}-p_{i-2}|)
	# Wait, comisd src, dst sets flags based on dst - src.
	# comisd %xmm10, %xmm11 means compare xmm11 with xmm10.
	# jbe jumps if xmm11 <= xmm10, i.e., eps <= |p_{i+2}-p_{i-2}|.
	# In that case, denom = |p_{i+2}-p_{i-2}| = xmm10.
	# Otherwise, denom = eps = xmm11.
	# Let me fix this.

	# Redo denom:
	# We want denom = max(xmm10, eps)
	# If xmm10 >= eps, denom = xmm10
	# If xmm10 < eps, denom = eps
	comisd .Leps(%rip), %xmm10   # compare xmm10 with eps
	jae .Ldenom_is_xmm10
	movsd .Leps(%rip), %xmm11    # denom = eps
	jmp .Ldenom_set
.Ldenom_is_xmm10:
	movsd %xmm10, %xmm11         # denom = xmm10
.Ldenom_set:
	# xmm11 = denom

	# b = d / denom = xmm9 / xmm11
	movsd %xmm9, %xmm12
	divsd %xmm11, %xmm12         # xmm12 = b

	# z = d / (gamma_i * p_i) = xmm9 / (xmm3 * xmm2)
	movsd %xmm3, %xmm13
	mulsd %xmm2, %xmm13          # xmm13 = gamma_i * p_i
	divsd %xmm13, %xmm9          # xmm9 = z

	# Now: xmm12 = b, xmm9 = z

	# Check if vx_{i+1} < vx_i
	# vx_i is in xmm4, vx_{i+1} is in xmm6
	comisd %xmm4, %xmm6          # compare xmm6 (vx_{i+1}) with xmm4 (vx_i)
	jae .Lvx_not_less            # if vx_{i+1} >= vx_i, flat[i] = 1.0

	# vx_{i+1} < vx_i
	# Compute val1 = (0.85 - b) / 0.10 = 8.5 - 10*b
	# 10 * b
	movsd .Lten(%rip), %xmm14
	mulsd %xmm12, %xmm14         # xmm14 = 10 * b
	# 8.5 - 10*b
	movsd .Leightfive(%rip), %xmm15
	subsd %xmm14, %xmm15         # xmm15 = 8.5 - 10*b = val1_raw

	# Clamp val1 to [0, 1]
	comisd .Lzero_f(%rip), %xmm15
	jb .Lval1_neg
	comisd .Lone_f(%rip), %xmm15
	jbe .Lval1_ok
	movsd .Lone_f(%rip), %xmm15
	jmp .Lval1_done
.Lval1_neg:
	movsd .Lzero_f(%rip), %xmm15
.Lval1_ok:
.Lval1_done:
	# xmm15 = val1 (clamped to [0,1])

	# Compute val2 = (0.75 - z) / 0.50 = 1.5 - 2*z
	# 2 * z
	movsd .Ltwo(%rip), %xmm14
	mulsd %xmm9, %xmm14          # xmm14 = 2 * z
	# 1.5 - 2*z
	movsd .Lone_point_five(%rip), %xmm13
	subsd %xmm14, %xmm13         # xmm13 = 1.5 - 2*z = val2_raw

	# Cap val2 at 1 (can be negative)
	comisd .Lone_f(%rip), %xmm13
	jbe .Lval2_ok
	movsd .Lone_f(%rip), %xmm13
.Lval2_ok:
	# xmm13 = val2 (capped at 1)

	# result = max(val1, val2)
	comisd %xmm13, %xmm15        # compare val1 (xmm15) with val2 (xmm13)
	jbe .Luse_val2
	# val1 > val2, use val1
	jmp .Lfinal_cap
.Luse_val2:
	movsd %xmm13, %xmm15         # xmm15 = val2
.Lfinal_cap:
	# xmm15 = max(val1, val2)
	# Cap at 1
	comisd .Lone_f(%rip), %xmm15
	jbe .Lstore_flat
	movsd .Lone_f(%rip), %xmm15
.Lstore_flat:
	# Store to flat[i]
	movq %rax, %rcx
	leaq (%r10,%rcx,8), %rcx
	movsd %xmm15, (%rcx)
	jmp .Lnext_iter

.Lvx_not_less:
	# flat[i] = 1.0
	movsd .Lone_f(%rip), %xmm15
	movq %rax, %rcx
	leaq (%r10,%rcx,8), %rcx
	movsd %xmm15, (%rcx)

.Lnext_iter:
	incq %rax
	jmp .Lloop_test

.Lloop_end:
	ret

	.size ni_flattening, .-ni_flattening
