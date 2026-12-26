.section .rodata
.align 8
const_1e_minus_99: .double 1.0e-99
const_0_85: .double 0.85
const_0_10: .double 0.10
const_0_75: .double 0.75
const_0_50: .double 0.50
const_1_0: .double 1.0
const_0_0: .double 0.0

.text
.globl ni_flattening
ni_flattening:
	/* rdi = n, rsi = q, rdx = flat */
	
	xor %rax, %rax               /* i = 0 */
	
.Lloop:
	cmp %rax, %rdi               /* Check if i < n */
	jge .Lend                    /* Exit loop if i >= n */
	
	/* Compute byte offset: r8 = i * 7 * 8 = i * 56 */
	mov %rax, %r8
	imul $56, %r8
	
	/* Load values from q array */
	movsd 32(%rsi,%r8), %xmm0         /* xmm0 = Q(i-2, PRES) */
	movsd 88(%rsi,%r8), %xmm1         /* xmm1 = Q(i-1, PRES) */
	movsd 200(%rsi,%r8), %xmm2        /* xmm2 = Q(i+1, PRES) */
	movsd 256(%rsi,%r8), %xmm3        /* xmm3 = Q(i+2, PRES) */
	movsd 144(%rsi,%r8), %xmm4        /* xmm4 = Q(i, PRES) */
	movsd 152(%rsi,%r8), %xmm5        /* xmm5 = Q(i, GAMC) */
	movsd 120(%rsi,%r8), %xmm6        /* xmm6 = Q(i, VELX) */
	movsd 176(%rsi,%r8), %xmm7        /* xmm7 = Q(i+1, VELX) */
	
	/* dp = Q(i+1, PRES) - Q(i-1, PRES) */
	subsd %xmm1, %xmm2
	movsd %xmm2, %xmm8                /* xmm8 = dp */
	
	/* dp2 = Q(i+2, PRES) - Q(i-2, PRES) */
	subsd %xmm0, %xmm3
	movsd %xmm3, %xmm9                /* xmm9 = dp2 */
	
	/* |dp| */
	xorpd %xmm0, %xmm0
	subsd %xmm8, %xmm0                /* xmm0 = -dp */
	comisd %xmm0, %xmm8
	jae .Ldp_positive
	movsd %xmm0, %xmm8
.Ldp_positive:
	
	/* |dp2| */
	xorpd %xmm0, %xmm0
	subsd %xmm9, %xmm0                /* xmm0 = -dp2 */
	comisd %xmm0, %xmm9
	jae .Ldp2_positive
	movsd %xmm0, %xmm9
.Ldp2_positive:
	
	/* Clamp dp2 to 1e-99 from below */
	movsd const_1e_minus_99(%rip), %xmm10
	comisd %xmm10, %xmm9
	ja .Ldp2_large
	movsd %xmm10, %xmm9
.Ldp2_large:
	
	/* b = dp / dp2 */
	movsd %xmm8, %xmm11
	divsd %xmm9, %xmm11                /* xmm11 = b */
	
	/* z = dp / (GAMC * PRES) */
	movsd %xmm5, %xmm10
	mulsd %xmm4, %xmm10
	movsd %xmm8, %xmm12
	divsd %xmm10, %xmm12               /* xmm12 = z */
	
	/* a = (0.85 - b) / 0.10 */
	movsd const_0_85(%rip), %xmm10
	subsd %xmm11, %xmm10
	movsd const_0_10(%rip), %xmm13
	divsd %xmm13, %xmm10               /* xmm10 = a */
	
	/* Clamp a to [0, 1] */
	movsd const_1_0(%rip), %xmm13
	comisd %xmm13, %xmm10
	jb .La_not_too_large
	movsd %xmm13, %xmm10
.La_not_too_large:
	movsd const_0_0(%rip), %xmm13
	comisd %xmm13, %xmm10
	ja .La_not_negative
	movsd %xmm13, %xmm10
.La_not_negative:
	
	/* f = 1.0 */
	movsd const_1_0(%rip), %xmm11
	
	/* if (Q(i+1, VELX) < Q(i, VELX)) */
	comisd %xmm6, %xmm7
	jae .Lno_compression
	
	/* fz = (0.75 - z) / 0.50 */
	movsd const_0_75(%rip), %xmm13
	subsd %xmm12, %xmm13
	movsd const_0_50(%rip), %xmm14
	divsd %xmm14, %xmm13               /* xmm13 = fz */
	
	/* Clamp fz to [0, 1] */
	movsd const_1_0(%rip), %xmm14
	comisd %xmm14, %xmm13
	jb .Lfz_not_too_large
	movsd %xmm14, %xmm13
.Lfz_not_too_large:
	movsd const_0_0(%rip), %xmm14
	comisd %xmm14, %xmm13
	ja .Lfz_not_negative
	movsd %xmm14, %xmm13
.Lfz_not_negative:
	
	/* f = fz (default) */
	movsd %xmm13, %xmm11
	
	/* if (a > fz), f = a */
	comisd %xmm13, %xmm10
	jbe .Lf_done
	movsd %xmm10, %xmm11
	
.Lf_done:
.Lno_compression:
	
	/* flat[i] = f < 1.0 ? f : 1.0 */
	movsd const_1_0(%rip), %xmm13
	comisd %xmm13, %xmm11
	jb .Lf_less_than_one
	movsd %xmm13, %xmm11
.Lf_less_than_one:
	
	/* Store result */
	movsd %xmm11, (%rdx,%rax,8)
	
	inc %rax
	jmp .Lloop
	
.Lend:
	ret
