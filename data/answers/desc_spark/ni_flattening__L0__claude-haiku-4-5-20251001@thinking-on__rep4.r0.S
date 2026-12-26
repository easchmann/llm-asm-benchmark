.text
.globl ni_flattening

ni_flattening:
	# rdi = n, rsi = q, rdx = flat
	xor     %r8, %r8                # i = 0
	
.L_loop:
	cmp     %r8, %rdi
	jle     .L_done
	
	# base = 7*i + 14
	mov     $7, %r9
	imul    %r8, %r9
	add     $14, %r9
	
	# dp = |Q(i+1, PRES) - Q(i-1, PRES)|
	movsd   88(%rsi, %r9, 8), %xmm0  # q[base+11]*8
	movsd   -24(%rsi, %r9, 8), %xmm1 # q[base-3]*8
	subsd   %xmm1, %xmm0
	xorpd   %xmm1, %xmm1
	comisd  %xmm1, %xmm0
	jae     .L_dp_abs_ok
	xorpd   %xmm7, %xmm7
	subsd   %xmm0, %xmm7
	movsd   %xmm7, %xmm0
.L_dp_abs_ok:
	movsd   %xmm0, %xmm6
	
	# dp2 = |Q(i+2, PRES) - Q(i-2, PRES)|
	movsd   144(%rsi, %r9, 8), %xmm0  # q[base+18]*8
	movsd   -80(%rsi, %r9, 8), %xmm1  # q[base-10]*8
	subsd   %xmm1, %xmm0
	xorpd   %xmm1, %xmm1
	comisd  %xmm1, %xmm0
	jae     .L_dp2_abs_ok
	xorpd   %xmm7, %xmm7
	subsd   %xmm0, %xmm7
	movsd   %xmm7, %xmm0
.L_dp2_abs_ok:
	
	# b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)
	movsd   .L_1e99(%rip), %xmm1
	comisd  %xmm1, %xmm0
	ja      .L_use_dp2
	movsd   .L_1e99(%rip), %xmm0
.L_use_dp2:
	movsd   %xmm6, %xmm1
	divsd   %xmm0, %xmm1             # xmm1 = b
	
	# z = dp / (Q(i, GAMC) * Q(i, PRES))
	movsd   40(%rsi, %r9, 8), %xmm0  # Q(i, GAMC)
	movsd   32(%rsi, %r9, 8), %xmm2  # Q(i, PRES)
	mulsd   %xmm2, %xmm0
	movsd   %xmm6, %xmm3
	divsd   %xmm0, %xmm3             # xmm3 = z
	
	# a = (0.85 - b) / 0.10
	movsd   .L_085(%rip), %xmm0
	subsd   %xmm1, %xmm0
	movsd   .L_010(%rip), %xmm2
	divsd   %xmm2, %xmm0
	
	# a = clamp(a, 0.0, 1.0)
	movsd   .L_1p0(%rip), %xmm2
	minsd   %xmm2, %xmm0
	xorpd   %xmm2, %xmm2
	maxsd   %xmm2, %xmm0
	
	movsd   .L_1p0(%rip), %xmm4      # f = 1.0
	
	# if (Q(i+1, VELX) < Q(i, VELX))
	movsd   64(%rsi, %r9, 8), %xmm5  # Q(i+1, VELX)
	movsd   8(%rsi, %r9, 8), %xmm2   # Q(i, VELX)
	comisd  %xmm2, %xmm5
	jae     .L_skip_if
	
	# fz = (0.75 - z) / 0.50
	movsd   .L_075(%rip), %xmm5
	subsd   %xmm3, %xmm5
	movsd   .L_050(%rip), %xmm2
	divsd   %xmm2, %xmm5
	
	# fz = clamp(fz, 0.0, 1.0)
	movsd   .L_1p0(%rip), %xmm2
	minsd   %xmm2, %xmm5
	xorpd   %xmm2, %xmm2
	maxsd   %xmm2, %xmm5
	
	# f = max(a, fz)
	comisd  %xmm5, %xmm0
	ja      .L_f_is_a
	movsd   %xmm5, %xmm4
	jmp     .L_f_set
.L_f_is_a:
	movsd   %xmm0, %xmm4
	
.L_f_set:
.L_skip_if:
	# flat[i] = min(f, 1.0)
	movsd   .L_1p0(%rip), %xmm0
	minsd   %xmm4, %xmm0
	movsd   %xmm0, (%rdx, %r8, 8)
	
	inc     %r8
	jmp     .L_loop
	
.L_done:
	ret

.data
.align 8
.L_085:  .double 0.85
.L_010:  .double 0.10
.L_050:  .double 0.50
.L_075:  .double 0.75
.L_1p0:  .double 1.0
.L_1e99: .double 1e-99
