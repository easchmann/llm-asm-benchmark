	.section .rodata
	.p2align 3
.LC_spark_half:
	.double 0.5

	.equ SPARK_TINY,   -8
	.equ SPARK_L_RHO,  -16
	.equ SPARK_L_U,    -24
	.equ SPARK_L_V,    -32
	.equ SPARK_L_W,    -40
	.equ SPARK_L_P,    -48
	.equ SPARK_L_G,    -56
	.equ SPARK_L_EPS,  -64
	.equ SPARK_L_C,    -72
	.equ SPARK_L_E,    -80
	.equ SPARK_R_RHO,  -88
	.equ SPARK_R_U,    -96
	.equ SPARK_R_V,    -104
	.equ SPARK_R_W,    -112
	.equ SPARK_R_P,    -120
	.equ SPARK_R_G,    -128
	.equ SPARK_R_EPS,  -136
	.equ SPARK_R_C,    -144
	.equ SPARK_R_E,    -152
	.equ SPARK_SL,     -160
	.equ SPARK_SR,     -168
	.equ SPARK_QSTAR,  -176
	.equ SPARK_PSTAR,  -184
	.equ SPARK_NL,     -192
	.equ SPARK_NR,     -200

	.equ SPARK_UL,     -240
	.equ SPARK_UR,     -280
	.equ SPARK_FL,     -320
	.equ SPARK_FR,     -360
	.equ SPARK_USL,    -400
	.equ SPARK_USR,    -440
	.equ SPARK_DL,     -448
	.equ SPARK_DR,     -456
	.equ SPARK_DEN,    -464
	.equ SPARK_HDEN,   -472

	.text
	.globl spark_riemann
	.type spark_riemann, @function
spark_riemann:
	pushq %rbp
	movq %rsp, %rbp
	subq $512, %rsp

	movsd %xmm0, SPARK_TINY(%rbp)
	addq $56, %rsi
	incq %rdi
	pxor %xmm15, %xmm15

.Lface_loop:
	/* Load the left state and apply the low-density/pressure tests. */
	movsd 0(%rdx), %xmm0
	movsd %xmm0, SPARK_L_RHO(%rbp)
	comisd SPARK_TINY(%rbp), %xmm0
	jb .Lzero_flux
	movsd 8(%rdx), %xmm0
	movsd %xmm0, SPARK_L_U(%rbp)
	movsd 16(%rdx), %xmm0
	movsd %xmm0, SPARK_L_V(%rbp)
	movsd 24(%rdx), %xmm0
	movsd %xmm0, SPARK_L_W(%rbp)
	movsd 32(%rdx), %xmm0
	movsd %xmm0, SPARK_L_P(%rbp)
	comisd SPARK_TINY(%rbp), %xmm0
	jb .Lzero_flux
	movsd 40(%rdx), %xmm0
	movsd %xmm0, SPARK_L_G(%rbp)
	movsd 48(%rdx), %xmm0
	movsd %xmm0, SPARK_L_EPS(%rbp)

	/* Load the right state and apply the same tests. */
	movsd 0(%rsi), %xmm0
	movsd %xmm0, SPARK_R_RHO(%rbp)
	comisd SPARK_TINY(%rbp), %xmm0
	jb .Lzero_flux
	movsd 8(%rsi), %xmm0
	movsd %xmm0, SPARK_R_U(%rbp)
	movsd 16(%rsi), %xmm0
	movsd %xmm0, SPARK_R_V(%rbp)
	movsd 24(%rsi), %xmm0
	movsd %xmm0, SPARK_R_W(%rbp)
	movsd 32(%rsi), %xmm0
	movsd %xmm0, SPARK_R_P(%rbp)
	comisd SPARK_TINY(%rbp), %xmm0
	jb .Lzero_flux
	movsd 40(%rsi), %xmm0
	movsd %xmm0, SPARK_R_G(%rbp)
	movsd 48(%rsi), %xmm0
	movsd %xmm0, SPARK_R_EPS(%rbp)

	/* Sound speeds. */
	movsd SPARK_L_G(%rbp), %xmm0
	mulsd SPARK_L_P(%rbp), %xmm0
	divsd SPARK_L_RHO(%rbp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, SPARK_L_C(%rbp)

	movsd SPARK_R_G(%rbp), %xmm0
	mulsd SPARK_R_P(%rbp), %xmm0
	divsd SPARK_R_RHO(%rbp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, SPARK_R_C(%rbp)

	/* SL = min(uL-cL,uR-cR), SR = max(uL+cL,uR+cR). */
	movsd SPARK_L_U(%rbp), %xmm0
	subsd SPARK_L_C(%rbp), %xmm0
	movsd SPARK_R_U(%rbp), %xmm1
	subsd SPARK_R_C(%rbp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, SPARK_SL(%rbp)

	movsd SPARK_L_U(%rbp), %xmm0
	addsd SPARK_L_C(%rbp), %xmm0
	movsd SPARK_R_U(%rbp), %xmm1
	addsd SPARK_R_C(%rbp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, SPARK_SR(%rbp)

	/* Total energies per unit volume. */
	movsd SPARK_L_U(%rbp), %xmm0
	mulsd %xmm0, %xmm0
	movsd SPARK_L_V(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd SPARK_L_W(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd SPARK_L_RHO(%rbp), %xmm0
	mulsd .LC_spark_half(%rip), %xmm0
	addsd SPARK_L_EPS(%rbp), %xmm0
	movsd %xmm0, SPARK_L_E(%rbp)

	movsd SPARK_R_U(%rbp), %xmm0
	mulsd %xmm0, %xmm0
	movsd SPARK_R_V(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd SPARK_R_W(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd SPARK_R_RHO(%rbp), %xmm0
	mulsd .LC_spark_half(%rip), %xmm0
	addsd SPARK_R_EPS(%rbp), %xmm0
	movsd %xmm0, SPARK_R_E(%rbp)

	/* Conserved left state UL. */
	movsd SPARK_L_RHO(%rbp), %xmm0
	movsd %xmm0, SPARK_UL(%rbp)
	movsd SPARK_L_U(%rbp), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, SPARK_UL+8(%rbp)
	movsd SPARK_L_V(%rbp), %xmm2
	mulsd %xmm0, %xmm2
	movsd %xmm2, SPARK_UL+16(%rbp)
	movsd SPARK_L_W(%rbp), %xmm2
	mulsd %xmm0, %xmm2
	movsd %xmm2, SPARK_UL+24(%rbp)
	movsd SPARK_L_E(%rbp), %xmm1
	movsd %xmm1, SPARK_UL+32(%rbp)

	/* Physical left flux FL. */
	movsd SPARK_UL+8(%rbp), %xmm0
	movsd %xmm0, SPARK_FL(%rbp)
	mulsd SPARK_L_U(%rbp), %xmm0
	addsd SPARK_L_P(%rbp), %xmm0
	movsd %xmm0, SPARK_FL+8(%rbp)
	movsd SPARK_UL+8(%rbp), %xmm0
	mulsd SPARK_L_V(%rbp), %xmm0
	movsd %xmm0, SPARK_FL+16(%rbp)
	movsd SPARK_UL+8(%rbp), %xmm0
	mulsd SPARK_L_W(%rbp), %xmm0
	movsd %xmm0, SPARK_FL+24(%rbp)
	movsd SPARK_L_E(%rbp), %xmm0
	addsd SPARK_L_P(%rbp), %xmm0
	mulsd SPARK_L_U(%rbp), %xmm0
	movsd %xmm0, SPARK_FL+32(%rbp)

	/* Conserved right state UR. */
	movsd SPARK_R_RHO(%rbp), %xmm0
	movsd %xmm0, SPARK_UR(%rbp)
	movsd SPARK_R_U(%rbp), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, SPARK_UR+8(%rbp)
	movsd SPARK_R_V(%rbp), %xmm2
	mulsd %xmm0, %xmm2
	movsd %xmm2, SPARK_UR+16(%rbp)
	movsd SPARK_R_W(%rbp), %xmm2
	mulsd %xmm0, %xmm2
	movsd %xmm2, SPARK_UR+24(%rbp)
	movsd SPARK_R_E(%rbp), %xmm1
	movsd %xmm1, SPARK_UR+32(%rbp)

	/* Physical right flux FR. */
	movsd SPARK_UR+8(%rbp), %xmm0
	movsd %xmm0, SPARK_FR(%rbp)
	mulsd SPARK_R_U(%rbp), %xmm0
	addsd SPARK_R_P(%rbp), %xmm0
	movsd %xmm0, SPARK_FR+8(%rbp)
	movsd SPARK_UR+8(%rbp), %xmm0
	mulsd SPARK_R_V(%rbp), %xmm0
	movsd %xmm0, SPARK_FR+16(%rbp)
	movsd SPARK_UR+8(%rbp), %xmm0
	mulsd SPARK_R_W(%rbp), %xmm0
	movsd %xmm0, SPARK_FR+24(%rbp)
	movsd SPARK_R_E(%rbp), %xmm0
	addsd SPARK_R_P(%rbp), %xmm0
	mulsd SPARK_R_U(%rbp), %xmm0
	movsd %xmm0, SPARK_FR+32(%rbp)

	/* Select HLLE only in hybrid mode next to a flagged cell. */
	testq %r8, %r8
	je .Lhllc
	movq (%rcx), %r10
	orq 8(%rcx), %r10
	jne .Lhlle

.Lhllc:
	movsd SPARK_SL(%rbp), %xmm0
	comisd %xmm15, %xmm0
	jae .Lcopy_fl

	/* NL = SL-uL and NR = SR-uR. */
	movsd SPARK_SL(%rbp), %xmm0
	subsd SPARK_L_U(%rbp), %xmm0
	movsd %xmm0, SPARK_NL(%rbp)
	movsd SPARK_SR(%rbp), %xmm1
	subsd SPARK_R_U(%rbp), %xmm1
	movsd %xmm1, SPARK_NR(%rbp)

	/* Contact-wave speed q*. */
	movsd SPARK_R_RHO(%rbp), %xmm0
	mulsd SPARK_NR(%rbp), %xmm0
	movsd SPARK_L_RHO(%rbp), %xmm1
	mulsd SPARK_NL(%rbp), %xmm1
	subsd %xmm1, %xmm0
	movsd %xmm0, SPARK_DEN(%rbp)

	movsd SPARK_UR+8(%rbp), %xmm2
	mulsd SPARK_NR(%rbp), %xmm2
	movsd SPARK_UL+8(%rbp), %xmm3
	mulsd SPARK_NL(%rbp), %xmm3
	subsd %xmm3, %xmm2
	addsd SPARK_L_P(%rbp), %xmm2
	subsd SPARK_R_P(%rbp), %xmm2
	divsd SPARK_DEN(%rbp), %xmm2
	movsd %xmm2, SPARK_QSTAR(%rbp)

	/* Star-region pressure p*. */
	movsd SPARK_L_RHO(%rbp), %xmm0
	mulsd SPARK_NL(%rbp), %xmm0
	movsd SPARK_QSTAR(%rbp), %xmm1
	subsd SPARK_L_U(%rbp), %xmm1
	mulsd %xmm1, %xmm0
	addsd SPARK_L_P(%rbp), %xmm0
	movsd %xmm0, SPARK_PSTAR(%rbp)

	movsd SPARK_QSTAR(%rbp), %xmm0
	comisd %xmm15, %xmm0
	jae .Lhllc_left
	movsd SPARK_SR(%rbp), %xmm0
	comisd %xmm15, %xmm0
	jae .Lhllc_right
	jmp .Lcopy_fr

.Lhllc_left:
	/* Construct U*_L. */
	movsd SPARK_SL(%rbp), %xmm0
	subsd SPARK_QSTAR(%rbp), %xmm0
	movsd %xmm0, SPARK_DL(%rbp)

	movsd SPARK_L_RHO(%rbp), %xmm0
	mulsd SPARK_NL(%rbp), %xmm0
	divsd SPARK_DL(%rbp), %xmm0
	movsd %xmm0, SPARK_USL(%rbp)

	movsd SPARK_QSTAR(%rbp), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, SPARK_USL+8(%rbp)

	movsd SPARK_UL+16(%rbp), %xmm1
	mulsd SPARK_NL(%rbp), %xmm1
	divsd SPARK_DL(%rbp), %xmm1
	movsd %xmm1, SPARK_USL+16(%rbp)

	movsd SPARK_UL+24(%rbp), %xmm1
	mulsd SPARK_NL(%rbp), %xmm1
	divsd SPARK_DL(%rbp), %xmm1
	movsd %xmm1, SPARK_USL+24(%rbp)

	movsd SPARK_L_E(%rbp), %xmm0
	mulsd SPARK_NL(%rbp), %xmm0
	movsd SPARK_PSTAR(%rbp), %xmm1
	mulsd SPARK_QSTAR(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd SPARK_L_P(%rbp), %xmm1
	mulsd SPARK_L_U(%rbp), %xmm1
	subsd %xmm1, %xmm0
	divsd SPARK_DL(%rbp), %xmm0
	movsd %xmm0, SPARK_USL+32(%rbp)

	/* FL + SL*(U*_L-UL). */
	xorl %eax, %eax
.Lhllc_left_loop:
	movsd SPARK_FL(%rbp,%rax), %xmm0
	movsd SPARK_USL(%rbp,%rax), %xmm1
	subsd SPARK_UL(%rbp,%rax), %xmm1
	mulsd SPARK_SL(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, (%r9,%rax)
	addq $8, %rax
	cmpq $40, %rax
	jne .Lhllc_left_loop
	jmp .Lnext_face

.Lhllc_right:
	/* Construct U*_R. */
	movsd SPARK_SR(%rbp), %xmm0
	subsd SPARK_QSTAR(%rbp), %xmm0
	movsd %xmm0, SPARK_DR(%rbp)

	movsd SPARK_R_RHO(%rbp), %xmm0
	mulsd SPARK_NR(%rbp), %xmm0
	divsd SPARK_DR(%rbp), %xmm0
	movsd %xmm0, SPARK_USR(%rbp)

	movsd SPARK_QSTAR(%rbp), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, SPARK_USR+8(%rbp)

	movsd SPARK_UR+16(%rbp), %xmm1
	mulsd SPARK_NR(%rbp), %xmm1
	divsd SPARK_DR(%rbp), %xmm1
	movsd %xmm1, SPARK_USR+16(%rbp)

	movsd SPARK_UR+24(%rbp), %xmm1
	mulsd SPARK_NR(%rbp), %xmm1
	divsd SPARK_DR(%rbp), %xmm1
	movsd %xmm1, SPARK_USR+24(%rbp)

	movsd SPARK_R_E(%rbp), %xmm0
	mulsd SPARK_NR(%rbp), %xmm0
	movsd SPARK_PSTAR(%rbp), %xmm1
	mulsd SPARK_QSTAR(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd SPARK_R_P(%rbp), %xmm1
	mulsd SPARK_R_U(%rbp), %xmm1
	subsd %xmm1, %xmm0
	divsd SPARK_DR(%rbp), %xmm0
	movsd %xmm0, SPARK_USR+32(%rbp)

	/* FR + SR*(U*_R-UR). */
	xorl %eax, %eax
.Lhllc_right_loop:
	movsd SPARK_FR(%rbp,%rax), %xmm0
	movsd SPARK_USR(%rbp,%rax), %xmm1
	subsd SPARK_UR(%rbp,%rax), %xmm1
	mulsd SPARK_SR(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, (%r9,%rax)
	addq $8, %rax
	cmpq $40, %rax
	jne .Lhllc_right_loop
	jmp .Lnext_face

.Lhlle:
	movsd SPARK_SL(%rbp), %xmm0
	comisd %xmm15, %xmm0
	ja .Lcopy_fl
	movsd SPARK_SR(%rbp), %xmm0
	comisd %xmm15, %xmm0
	jb .Lcopy_fr

	/* HLLE flux for a face straddling the contact wave. */
	movsd SPARK_SR(%rbp), %xmm0
	subsd SPARK_SL(%rbp), %xmm0
	movsd %xmm0, SPARK_HDEN(%rbp)

	xorl %eax, %eax
.Lhlle_loop:
	movsd SPARK_SR(%rbp), %xmm0
	mulsd SPARK_FL(%rbp,%rax), %xmm0
	movsd SPARK_SL(%rbp), %xmm1
	mulsd SPARK_FR(%rbp,%rax), %xmm1
	subsd %xmm1, %xmm0

	movsd SPARK_SR(%rbp), %xmm2
	mulsd SPARK_SL(%rbp), %xmm2
	movsd SPARK_UR(%rbp,%rax), %xmm3
	subsd SPARK_UL(%rbp,%rax), %xmm3
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm0

	divsd SPARK_HDEN(%rbp), %xmm0
	movsd %xmm0, (%r9,%rax)
	addq $8, %rax
	cmpq $40, %rax
	jne .Lhlle_loop
	jmp .Lnext_face

.Lcopy_fl:
	leaq SPARK_FL(%rbp), %r10
	jmp .Lcopy_five
.Lcopy_fr:
	leaq SPARK_FR(%rbp), %r10
.Lcopy_five:
	xorl %eax, %eax
.Lcopy_five_loop:
	movsd (%r10,%rax), %xmm0
	movsd %xmm0, (%r9,%rax)
	addq $8, %rax
	cmpq $40, %rax
	jne .Lcopy_five_loop
	jmp .Lnext_face

.Lzero_flux:
	pxor %xmm0, %xmm0
	movups %xmm0, 0(%r9)
	movups %xmm0, 16(%r9)
	movsd %xmm0, 32(%r9)

.Lnext_face:
	addq $56, %rsi
	addq $56, %rdx
	addq $8, %rcx
	addq $40, %r9
	decq %rdi
	jne .Lface_loop

	leave
	ret
	.size spark_riemann, .-spark_riemann

	.section .note.GNU-stack,"",@progbits
