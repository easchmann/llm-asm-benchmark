.globl ni_flattening
.text
ni_flattening:
	# rdi = n, rsi = q, rdx = flat
	test %rdi, %rdi
	jle .return
	
	xor %r8, %r8            # i = 0
	
.loop_i:
	cmp %r8, %rdi
	jle .return
	
	mov %r8, %r9
	imul $56, %r9           # r9 = 56*i (byte offset to q[7*i])
	add %rsi, %r9           # r9 = q + 56*i
	
	# Load pressures
	movsd 32(%r9), %xmm0    # p[i-2]
	movsd 88(%r9), %xmm1    # p[i-1]
	movsd 144(%r9), %xmm2   # p[i]
	movsd 200(%r9), %xmm3   # p[i+1]
	movsd 256(%r9), %xmm4   # p[i+2]
	
	# d = |p[i+1] - p[i-1]|
	movsd %xmm3, %xmm5
	subsd %xmm1, %xmm5      # xmm5 = p[i+1] - p[i-1]
	movsd %xmm5, %xmm6
	mulsd .LC_neg_one(%rip), %xmm6  # xmm6 = -d
	maxsd %xmm5, %xmm6      # xmm6 = |d|
	movsd %xmm6, %xmm5      # xmm5 = |d|
	
	# |p[i+2] - p[i-2]|
	movsd %xmm4, %xmm6
	subsd %xmm0, %xmm6
	movsd %xmm6, %xmm7
	mulsd .LC_neg_one(%rip), %xmm7
	maxsd %xmm6, %xmm7      # xmm7 = |p[i+2] - p[i-2]|
	
	# b = |d| / max(|p[i+2] - p[i-2]|, 1e-99)
	movsd .LC_minval(%rip), %xmm6
	maxsd %xmm7, %xmm6
	movsd %xmm5, %xmm7
	divsd %xmm6, %xmm7      # xmm7 = b
	
	# z = |d| / (gamma[i] * p[i])
	movsd 152(%r9), %xmm6   # gamma[i]
	mulsd %xmm2, %xmm6      # gamma * p
	movsd %xmm5, %xmm8
	divsd %xmm6, %xmm8      # xmm8 = z
	
	# Check if v_x[i+1] < v_x[i]
	movsd 176(%r9), %xmm9   # v_x[i+1]
	movsd 120(%r9), %xmm10  # v_x[i]
	ucomisd %xmm10, %xmm9
	jnb .flat_is_one
	
	# v_x[i+1] < v_x[i]: compute formula
	# term1 = max(0, min((0.85 - b) / 0.10, 1))
	movsd .LC_085(%rip), %xmm0
	subsd %xmm7, %xmm0      # 0.85 - b
	movsd .LC_010(%rip), %xmm1
	divsd %xmm1, %xmm0
	pxor %xmm1, %xmm1
	maxsd %xmm1, %xmm0
	movsd .LC_one(%rip), %xmm1
	minsd %xmm1, %xmm0      # term1
	
	# term2 = min((0.75 - z) / 0.50, 1)
	movsd .LC_075(%rip), %xmm2
	subsd %xmm8, %xmm2
	movsd .LC_050(%rip), %xmm1
	divsd %xmm1, %xmm2
	movsd .LC_one(%rip), %xmm1
	minsd %xmm1, %xmm2
	
	# flat[i] = max(term1, term2)
	maxsd %xmm2, %xmm0
	movsd .LC_one(%rip), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, (%rdx,%r8,8)
	jmp .next_i
	
.flat_is_one:
	movsd .LC_one(%rip), %xmm0
	movsd %xmm0, (%rdx,%r8,8)
	
.next_i:
	inc %r8
	jmp .loop_i
	
.return:
	ret

.section .rodata
.LC_neg_one:
	.double -1.0
.LC_minval:
	.double 1.0e-99
.LC_one:
	.double 1.0
.LC_085:
	.double 0.85
.LC_010:
	.double 0.10
.LC_075:
	.double 0.75
.LC_050:
	.double 0.50
