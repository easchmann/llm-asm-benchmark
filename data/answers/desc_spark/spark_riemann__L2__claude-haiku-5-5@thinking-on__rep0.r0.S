/* spark_riemann: HLLC Riemann solver with HLLE switch (scalar SSE2, AT&T syntax) */

	.section .rodata
	.align 8
half:
	.double 0.5

	.text
	.macro CHKPOS off
	movsd \off(%rsp), %xmm1
	xorpd %xmm2, %xmm2
	ucomisd %xmm2, %xmm1          /* x vs 0 */
	jbe 1f                        /* skip unless x > 0 */
	ucomisd 208(%rsp), %xmm1      /* x vs tiny */
	jb zero_flux                  /* 0 < x < tiny -> zero flux */
1:
	.endm

	.globl spark_riemann
	.type spark_riemann, @function
spark_riemann:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $456, %rsp

	/* Local frame layout (offsets from %rsp):
	   0..48   left  state: rho,u,v,w,p,gamma,eps
	   56..104 right state: rho,u,v,w,p,gamma,eps
	   112 cL, 120 cR, 128 SL, 136 SR, 144 EL, 152 ER
	   160 q*, 168 p*, 176 NL, 184 NR, 192 DL, 200 DR
	   208 tiny, 216 hybrid
	   224..256 FL[5], 264..296 FR[5], 304..336 UL[5], 344..376 UR[5]
	   384 temp, 408..440 D[5] (U*-U) */

	movq %rdi, %r13               /* n */
	movq %rsi, %r14               /* qm */
	movq %rdx, %r15               /* qp */
	movq %rcx, %rbx               /* shock */
	movq %r9, %rbp                /* flux */
	movq %r8, 216(%rsp)           /* hybrid */
	movsd %xmm0, 208(%rsp)        /* tiny */
	xorl %r12d, %r12d             /* f = 0 */

face_loop:
	cmpq %r13, %r12
	jg done

	leaq (%r12,%r12,4), %r11      /* r11 = 5f */
	movq %r12, %rax
	imulq $7, %rax, %rax          /* rax = 7f */

	/* left state: qp[7f + v] */
	leaq (%r15,%rax,8), %r10
	xorl %ecx, %ecx
copyL:
	movsd (%r10,%rcx,8), %xmm0
	movsd %xmm0, (%rsp,%rcx,8)
	incq %rcx
	cmpq $7, %rcx
	jb copyL

	/* right state: qm[7(f+1) + v] */
	leaq 7(%rax), %rdx
	leaq (%r14,%rdx,8), %r10
	xorl %ecx, %ecx
copyR:
	movsd (%r10,%rcx,8), %xmm0
	movsd %xmm0, 56(%rsp,%rcx,8)
	incq %rcx
	cmpq $7, %rcx
	jb copyR

	/* zero-flux checks: rho_L, p_L, rho_R, p_R */
	CHKPOS 0
	CHKPOS 32
	CHKPOS 56
	CHKPOS 88

	/* sound speeds */
	movsd 40(%rsp), %xmm0
	mulsd 32(%rsp), %xmm0
	divsd 0(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, 112(%rsp)        /* cL */
	movsd 96(%rsp), %xmm0
	mulsd 88(%rsp), %xmm0
	divsd 56(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, 120(%rsp)        /* cR */

	/* wave speeds */
	movsd 8(%rsp), %xmm0
	subsd 112(%rsp), %xmm0        /* uL - cL */
	movsd 64(%rsp), %xmm1
	subsd 120(%rsp), %xmm1        /* uR - cR */
	minsd %xmm1, %xmm0
	movsd %xmm0, 128(%rsp)        /* SL */
	movsd 8(%rsp), %xmm2
	addsd 112(%rsp), %xmm2        /* uL + cL */
	movsd 64(%rsp), %xmm3
	addsd 120(%rsp), %xmm3        /* uR + cR */
	maxsd %xmm3, %xmm2
	movsd %xmm2, 136(%rsp)        /* SR */

	/* total energies */
	movsd 8(%rsp), %xmm0
	mulsd %xmm0, %xmm0
	movsd 16(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd 0(%rsp), %xmm0
	mulsd half(%rip), %xmm0
	addsd 48(%rsp), %xmm0
	movsd %xmm0, 144(%rsp)        /* EL */

	movsd 64(%rsp), %xmm0
	mulsd %xmm0, %xmm0
	movsd 72(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 80(%rsp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd 56(%rsp), %xmm0
	mulsd half(%rip), %xmm0
	addsd 104(%rsp), %xmm0
	movsd %xmm0, 152(%rsp)        /* ER */

	/* conserved states UL (304..336) and UR (344..376) */
	movsd 0(%rsp), %xmm0
	movsd %xmm0, 304(%rsp)
	movsd 0(%rsp), %xmm1
	mulsd 8(%rsp), %xmm1
	movsd %xmm1, 312(%rsp)
	movsd 0(%rsp), %xmm1
	mulsd 16(%rsp), %xmm1
	movsd %xmm1, 320(%rsp)
	movsd 0(%rsp), %xmm1
	mulsd 24(%rsp), %xmm1
	movsd %xmm1, 328(%rsp)
	movsd 144(%rsp), %xmm1
	movsd %xmm1, 336(%rsp)

	movsd 56(%rsp), %xmm0
	movsd %xmm0, 344(%rsp)
	movsd 56(%rsp), %xmm1
	mulsd 64(%rsp), %xmm1
	movsd %xmm1, 352(%rsp)
	movsd 56(%rsp), %xmm1
	mulsd 72(%rsp), %xmm1
	movsd %xmm1, 360(%rsp)
	movsd 56(%rsp), %xmm1
	mulsd 80(%rsp), %xmm1
	movsd %xmm1, 368(%rsp)
	movsd 152(%rsp), %xmm1
	movsd %xmm1, 376(%rsp)

	/* FL (224..256) */
	movsd 312(%rsp), %xmm0
	movsd %xmm0, 224(%rsp)
	movsd 312(%rsp), %xmm1
	mulsd 8(%rsp), %xmm1
	addsd 32(%rsp), %xmm1
	movsd %xmm1, 232(%rsp)
	movsd 312(%rsp), %xmm1
	mulsd 16(%rsp), %xmm1
	movsd %xmm1, 240(%rsp)
	movsd 312(%rsp), %xmm1
	mulsd 24(%rsp), %xmm1
	movsd %xmm1, 248(%rsp)
	movsd 144(%rsp), %xmm1
	addsd 32(%rsp), %xmm1
	mulsd 8(%rsp), %xmm1
	movsd %xmm1, 256(%rsp)

	/* FR (264..296) */
	movsd 352(%rsp), %xmm0
	movsd %xmm0, 264(%rsp)
	movsd 352(%rsp), %xmm1
	mulsd 64(%rsp), %xmm1
	addsd 88(%rsp), %xmm1
	movsd %xmm1, 272(%rsp)
	movsd 352(%rsp), %xmm1
	mulsd 72(%rsp), %xmm1
	movsd %xmm1, 280(%rsp)
	movsd 352(%rsp), %xmm1
	mulsd 80(%rsp), %xmm1
	movsd %xmm1, 288(%rsp)
	movsd 152(%rsp), %xmm1
	addsd 88(%rsp), %xmm1
	mulsd 64(%rsp), %xmm1
	movsd %xmm1, 296(%rsp)

	/* select solver: HLLE if hybrid && (shock[f] || shock[f+1]) */
	cmpq $0, 216(%rsp)
	je do_hllc
	cmpq $0, (%rbx,%r12,8)
	jne do_hlle
	cmpq $0, 8(%rbx,%r12,8)
	jne do_hlle

do_hllc:
	/* N_L = SL - uL, N_R = SR - uR */
	movsd 128(%rsp), %xmm0
	subsd 8(%rsp), %xmm0
	movsd %xmm0, 176(%rsp)
	movsd 136(%rsp), %xmm0
	subsd 64(%rsp), %xmm0
	movsd %xmm0, 184(%rsp)

	/* q* numerator: rhoR uR NR - rhoL uL NL + pL - pR */
	movsd 56(%rsp), %xmm0
	mulsd 64(%rsp), %xmm0
	mulsd 184(%rsp), %xmm0
	movsd 0(%rsp), %xmm1
	mulsd 8(%rsp), %xmm1
	mulsd 176(%rsp), %xmm1
	subsd %xmm1, %xmm0
	addsd 32(%rsp), %xmm0
	subsd 88(%rsp), %xmm0
	/* q* denominator: rhoR NR - rhoL NL */
	movsd 56(%rsp), %xmm2
	mulsd 184(%rsp), %xmm2
	movsd 0(%rsp), %xmm3
	mulsd 176(%rsp), %xmm3
	subsd %xmm3, %xmm2
	divsd %xmm2, %xmm0
	movsd %xmm0, 160(%rsp)        /* q* */

	/* DL = SL - q*, DR = SR - q* */
	movsd 128(%rsp), %xmm0
	subsd 160(%rsp), %xmm0
	movsd %xmm0, 192(%rsp)
	movsd 136(%rsp), %xmm0
	subsd 160(%rsp), %xmm0
	movsd %xmm0, 200(%rsp)

	/* p* = rhoL NL (q* - uL) + pL */
	movsd 160(%rsp), %xmm0
	subsd 8(%rsp), %xmm0
	mulsd 0(%rsp), %xmm0
	mulsd 176(%rsp), %xmm0
	addsd 32(%rsp), %xmm0
	movsd %xmm0, 168(%rsp)

	/* branch selection */
	xorpd %xmm1, %xmm1
	movsd 128(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jae copy_FL                   /* SL >= 0 */
	movsd 160(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jae left_star                 /* SL < 0, q* >= 0 */
	movsd 136(%rsp), %xmm0
	ucomisd %xmm1, %xmm0
	jae right_star                /* SL < 0, q* < 0, SR >= 0 */
	jmp copy_FR

left_star:
	/* fL = rhoL NL / DL */
	movsd 0(%rsp), %xmm4
	mulsd 176(%rsp), %xmm4
	divsd 192(%rsp), %xmm4
	/* D0 = fL - UL0 */
	movsd %xmm4, %xmm0
	subsd 304(%rsp), %xmm0
	movsd %xmm0, 408(%rsp)
	/* D1 = fL q* - UL1 */
	movsd %xmm4, %xmm0
	mulsd 160(%rsp), %xmm0
	subsd 312(%rsp), %xmm0
	movsd %xmm0, 416(%rsp)
	/* D2 = fL vL - UL2 */
	movsd %xmm4, %xmm0
	mulsd 16(%rsp), %xmm0
	subsd 320(%rsp), %xmm0
	movsd %xmm0, 424(%rsp)
	/* D3 = fL wL - UL3 */
	movsd %xmm4, %xmm0
	mulsd 24(%rsp), %xmm0
	subsd 328(%rsp), %xmm0
	movsd %xmm0, 432(%rsp)
	/* D4 = (EL NL + p* q* - pL uL)/DL - UL4 */
	movsd 144(%rsp), %xmm0
	mulsd 176(%rsp), %xmm0
	movsd 168(%rsp), %xmm1
	mulsd 160(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd 32(%rsp), %xmm1
	mulsd 8(%rsp), %xmm1
	subsd %xmm1, %xmm0
	divsd 192(%rsp), %xmm0
	subsd 336(%rsp), %xmm0
	movsd %xmm0, 440(%rsp)
	movsd 128(%rsp), %xmm5       /* S = SL */
	leaq 224(%rsp), %r10         /* FL base */
	jmp combine

right_star:
	/* fR = rhoR NR / DR */
	movsd 56(%rsp), %xmm4
	mulsd 184(%rsp), %xmm4
	divsd 200(%rsp), %xmm4
	/* D0 = fR - UR0 */
	movsd %xmm4, %xmm0
	subsd 344(%rsp), %xmm0
	movsd %xmm0, 408(%rsp)
	/* D1 = fR q* - UR1 */
	movsd %xmm4, %xmm0
	mulsd 160(%rsp), %xmm0
	subsd 352(%rsp), %xmm0
	movsd %xmm0, 416(%rsp)
	/* D2 = fR vR - UR2 */
	movsd %xmm4, %xmm0
	mulsd 72(%rsp), %xmm0
	subsd 360(%rsp), %xmm0
	movsd %xmm0, 424(%rsp)
	/* D3 = fR wR - UR3 */
	movsd %xmm4, %xmm0
	mulsd 80(%rsp), %xmm0
	subsd 368(%rsp), %xmm0
	movsd %xmm0, 432(%rsp)
	/* D4 = (ER NR + p* q* - pR uR)/DR - UR4 */
	movsd 152(%rsp), %xmm0
	mulsd 184(%rsp), %xmm0
	movsd 168(%rsp), %xmm1
	mulsd 160(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd 88(%rsp), %xmm1
	mulsd 64(%rsp), %xmm1
	subsd %xmm1, %xmm0
	divsd 200(%rsp), %xmm0
	subsd 376(%rsp), %xmm0
	movsd %xmm0, 440(%rsp)
	movsd 136(%rsp), %xmm5       /* S = SR */
	leaq 264(%rsp), %r10         /* FR base */
	jmp combine

combine:
	/* flux_k = F_k + S * D_k */
	leaq (%rbp,%r11,8), %rdx
	xorl %ecx, %ecx
combine_loop:
	movsd 408(%rsp,%rcx,8), %xmm0
	mulsd %xmm5, %xmm0
	addsd (%r10,%rcx,8), %xmm0
	movsd %xmm0, (%rdx,%rcx,8)
	incq %rcx
	cmpq $5, %rcx
	jb combine_loop
	jmp next_face

do_hlle:
	xorpd %xmm1, %xmm1
	movsd 128(%rsp), %xmm0        /* SL */
	ucomisd %xmm1, %xmm0
	ja copy_FL                    /* SL > 0 */
	movsd 136(%rsp), %xmm2        /* SR */
	ucomisd %xmm1, %xmm2
	jb copy_FR                    /* SL <= 0, SR < 0 */

	movsd 128(%rsp), %xmm4        /* SL */
	movsd 136(%rsp), %xmm5        /* SR */
	movapd %xmm5, %xmm6
	mulsd %xmm4, %xmm6            /* SR SL */
	movsd 136(%rsp), %xmm7
	subsd 128(%rsp), %xmm7        /* SR - SL */
	leaq (%rbp,%r11,8), %rdx
	xorl %ecx, %ecx
hlle_loop:
	movsd 224(%rsp,%rcx,8), %xmm0 /* FL_k */
	mulsd %xmm5, %xmm0            /* SR FL */
	movsd 264(%rsp,%rcx,8), %xmm1 /* FR_k */
	mulsd %xmm4, %xmm1            /* SL FR */
	subsd %xmm1, %xmm0
	movsd 344(%rsp,%rcx,8), %xmm2 /* UR_k */
	subsd 304(%rsp,%rcx,8), %xmm2 /* UR_k - UL_k */
	mulsd %xmm6, %xmm2            /* SR SL (UR - UL) */
	addsd %xmm2, %xmm0
	divsd %xmm7, %xmm0
	movsd %xmm0, (%rdx,%rcx,8)
	incq %rcx
	cmpq $5, %rcx
	jb hlle_loop
	jmp next_face

copy_FL:
	leaq 224(%rsp), %r10
	jmp copy_common
copy_FR:
	leaq 264(%rsp), %r10
copy_common:
	leaq (%rbp,%r11,8), %rdx
	xorl %ecx, %ecx
copy_loop:
	movsd (%r10,%rcx,8), %xmm0
	movsd %xmm0, (%rdx,%rcx,8)
	incq %rcx
	cmpq $5, %rcx
	jb copy_loop
	jmp next_face

zero_flux:
	xorpd %xmm0, %xmm0
	leaq (%rbp,%r11,8), %rdx
	movsd %xmm0, 0(%rdx)
	movsd %xmm0, 8(%rdx)
	movsd %xmm0, 16(%rdx)
	movsd %xmm0, 24(%rdx)
	movsd %xmm0, 32(%rdx)

next_face:
	incq %r12
	jmp face_loop

done:
	addq $456, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size spark_riemann, .-spark_riemann
	.section .note.GNU-stack,"",@progbits
