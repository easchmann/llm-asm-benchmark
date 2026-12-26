	.section .rodata
	.align 16
.LC_absmask:
	.quad 0x7fffffffffffffff
	.quad 0x7fffffffffffffff
	.align 8
.LC_zero:
	.double 0.0
.LC_one:
	.double 1.0
.LC_two:
	.double 2.0
.LC_three:
	.double 3.0
.LC_four:
	.double 4.0
.LC_five:
	.double 5.0
.LC_six:
	.double 6.0
.LC_seven:
	.double 7.0
.LC_eleven:
	.double 11.0
.LC_half:
	.double 0.5
.LC_quarter:
	.double 0.25
.LC_point1:
	.double 0.1
.LC_point3:
	.double 0.3
.LC_point6:
	.double 0.6
.LC_point75:
	.double 0.75
.LC_point85:
	.double 0.85
.LC_thirteen_twelfths:
	.double 1.083333333333333333333333333333
.LC_beta_denom_min:
	.double 1.0e-99
.LC_smooth_eps:
	.double 1.0e-36

	.equ L_HYBRID,    -48
	.equ L_TINY,      -56
	.equ L_SMALLDENS, -64
	.equ L_SMALLPRES, -72
	.equ L_CVISC,     -80
	.equ L_COEF,      -88
	.equ L_RVAL,      -96
	.equ L_CL,       -104
	.equ L_CR,       -112
	.equ L_SL,       -120
	.equ L_SR,       -128
	.equ L_QS,       -136
	.equ L_PS,       -144
	.equ L_SS,       -152
	.equ L_VISC,     -160
	.equ L_UL,       -208
	.equ L_UR,       -256
	.equ L_FL,       -304
	.equ L_FR,       -352
	.equ L_STAR,     -400

	.text
	.globl spark_faceflux
	.type spark_faceflux, @function
spark_faceflux:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $512, %rsp

	movq %rdi, %r12
	movq %rsi, %r13
	movq %rdx, %r14
	movq %r8, %r15
	movq %rcx, L_HYBRID(%rbp)
	movsd %xmm0, L_TINY(%rbp)
	movsd %xmm1, L_SMALLDENS(%rbp)
	movsd %xmm2, L_SMALLPRES(%rbp)
	movsd %xmm3, L_CVISC(%rbp)

	/* Allocate (n+2) records, each containing two seven-double states. */
	leaq 2(%r12), %rax
	imulq $112, %rax, %rax
	addq $15, %rax
	andq $-16, %rax
	subq %rax, %rsp
	movq %rsp, %rbx

	/* Flatten and reconstruct cells -1 through n. */
	leaq 168(%r13), %r9
	movq %rbx, %r11
	xorl %r8d, %r8d

.Lcell_loop:
	movsd .LC_one(%rip), %xmm7
	leaq -56(%r9), %r10
	movl $3, %ecx

.Lflatten_j_loop:
	movsd 64(%r10), %xmm0
	comisd -48(%r10), %xmm0
	jae .Lflatten_value_one

	/* d = |p[j+1]-p[j-1]|. */
	movsd 88(%r10), %xmm1
	subsd -24(%r10), %xmm1
	andpd .LC_absmask(%rip), %xmm1

	/* beta denominator. */
	movsd 144(%r10), %xmm2
	subsd -80(%r10), %xmm2
	andpd .LC_absmask(%rip), %xmm2
	maxsd .LC_beta_denom_min(%rip), %xmm2

	movapd %xmm1, %xmm3
	divsd %xmm2, %xmm3
	movsd .LC_point85(%rip), %xmm4
	subsd %xmm3, %xmm4
	divsd .LC_point1(%rip), %xmm4
	xorpd %xmm5, %xmm5
	maxsd %xmm5, %xmm4
	minsd .LC_one(%rip), %xmm4

	/* z and the pressure-based value. */
	movsd 40(%r10), %xmm3
	mulsd 32(%r10), %xmm3
	movapd %xmm1, %xmm6
	divsd %xmm3, %xmm6
	movsd .LC_point75(%rip), %xmm3
	subsd %xmm6, %xmm3
	divsd .LC_half(%rip), %xmm3
	minsd .LC_one(%rip), %xmm3
	maxsd %xmm3, %xmm4
	jmp .Lflatten_have_value

.Lflatten_value_one:
	movsd .LC_one(%rip), %xmm4

.Lflatten_have_value:
	minsd %xmm4, %xmm7
	addq $56, %r10
	decl %ecx
	jne .Lflatten_j_loop

	movsd %xmm7, L_COEF(%rbp)

	/* Reconstruct each primitive variable independently. */
	xorl %edi, %edi

.Lvariable_loop:
	movsd -112(%r9,%rdi,1), %xmm0
	movsd -56(%r9,%rdi,1), %xmm1
	movsd (%r9,%rdi,1), %xmm2
	movsd 56(%r9,%rdi,1), %xmm3
	movsd 112(%r9,%rdi,1), %xmm4

	/* b1. */
	movapd %xmm0, %xmm5
	movapd %xmm1, %xmm8
	addsd %xmm8, %xmm8
	subsd %xmm8, %xmm5
	addsd %xmm2, %xmm5
	mulsd %xmm5, %xmm5
	mulsd .LC_thirteen_twelfths(%rip), %xmm5

	movapd %xmm0, %xmm8
	movapd %xmm1, %xmm9
	mulsd .LC_four(%rip), %xmm9
	subsd %xmm9, %xmm8
	movapd %xmm2, %xmm9
	mulsd .LC_three(%rip), %xmm9
	addsd %xmm9, %xmm8
	mulsd %xmm8, %xmm8
	mulsd .LC_quarter(%rip), %xmm8
	addsd %xmm8, %xmm5

	/* b2. */
	movapd %xmm1, %xmm6
	movapd %xmm2, %xmm8
	addsd %xmm8, %xmm8
	subsd %xmm8, %xmm6
	addsd %xmm3, %xmm6
	mulsd %xmm6, %xmm6
	mulsd .LC_thirteen_twelfths(%rip), %xmm6

	movapd %xmm1, %xmm8
	subsd %xmm3, %xmm8
	mulsd %xmm8, %xmm8
	mulsd .LC_quarter(%rip), %xmm8
	addsd %xmm8, %xmm6

	/* b3. */
	movapd %xmm2, %xmm7
	movapd %xmm3, %xmm8
	addsd %xmm8, %xmm8
	subsd %xmm8, %xmm7
	addsd %xmm4, %xmm7
	mulsd %xmm7, %xmm7
	mulsd .LC_thirteen_twelfths(%rip), %xmm7

	movapd %xmm2, %xmm8
	mulsd .LC_three(%rip), %xmm8
	movapd %xmm3, %xmm9
	mulsd .LC_four(%rip), %xmm9
	subsd %xmm9, %xmm8
	addsd %xmm4, %xmm8
	mulsd %xmm8, %xmm8
	mulsd .LC_quarter(%rip), %xmm8
	addsd %xmm8, %xmm7

	/* tau and c1,c2,c3. */
	movapd %xmm5, %xmm8
	subsd %xmm7, %xmm8
	andpd .LC_absmask(%rip), %xmm8

	movapd %xmm5, %xmm12
	addsd .LC_smooth_eps(%rip), %xmm12
	movapd %xmm8, %xmm9
	divsd %xmm12, %xmm9
	addsd .LC_one(%rip), %xmm9

	movapd %xmm6, %xmm12
	addsd .LC_smooth_eps(%rip), %xmm12
	movapd %xmm8, %xmm10
	divsd %xmm12, %xmm10
	addsd .LC_one(%rip), %xmm10

	movapd %xmm7, %xmm12
	addsd .LC_smooth_eps(%rip), %xmm12
	movapd %xmm8, %xmm11
	divsd %xmm12, %xmm11
	addsd .LC_one(%rip), %xmm11

	/* Right-face weighted polynomial sum. */
	movapd %xmm9, %xmm14
	mulsd .LC_point1(%rip), %xmm14
	movapd %xmm14, %xmm12

	movapd %xmm0, %xmm8
	mulsd .LC_two(%rip), %xmm8
	movapd %xmm1, %xmm15
	mulsd .LC_seven(%rip), %xmm15
	subsd %xmm15, %xmm8
	movapd %xmm2, %xmm15
	mulsd .LC_eleven(%rip), %xmm15
	addsd %xmm15, %xmm8
	divsd .LC_six(%rip), %xmm8
	mulsd %xmm14, %xmm8
	movapd %xmm8, %xmm13

	movapd %xmm10, %xmm14
	mulsd .LC_point6(%rip), %xmm14
	addsd %xmm14, %xmm12

	movapd %xmm2, %xmm8
	mulsd .LC_five(%rip), %xmm8
	movapd %xmm3, %xmm15
	mulsd .LC_two(%rip), %xmm15
	addsd %xmm15, %xmm8
	subsd %xmm1, %xmm8
	divsd .LC_six(%rip), %xmm8
	mulsd %xmm14, %xmm8
	addsd %xmm8, %xmm13

	movapd %xmm11, %xmm14
	mulsd .LC_point3(%rip), %xmm14
	addsd %xmm14, %xmm12

	movapd %xmm2, %xmm8
	mulsd .LC_two(%rip), %xmm8
	movapd %xmm3, %xmm15
	mulsd .LC_five(%rip), %xmm15
	addsd %xmm15, %xmm8
	subsd %xmm4, %xmm8
	divsd .LC_six(%rip), %xmm8
	mulsd %xmm14, %xmm8
	addsd %xmm8, %xmm13

	divsd %xmm12, %xmm13
	movsd %xmm13, L_RVAL(%rbp)

	/* Left-face weighted polynomial sum. */
	movapd %xmm9, %xmm14
	mulsd .LC_point3(%rip), %xmm14
	movapd %xmm14, %xmm12

	movapd %xmm1, %xmm8
	mulsd .LC_five(%rip), %xmm8
	movapd %xmm2, %xmm15
	mulsd .LC_two(%rip), %xmm15
	addsd %xmm15, %xmm8
	subsd %xmm0, %xmm8
	divsd .LC_six(%rip), %xmm8
	mulsd %xmm14, %xmm8
	movapd %xmm8, %xmm13

	movapd %xmm10, %xmm14
	mulsd .LC_point6(%rip), %xmm14
	addsd %xmm14, %xmm12

	movapd %xmm1, %xmm8
	mulsd .LC_two(%rip), %xmm8
	movapd %xmm2, %xmm15
	mulsd .LC_five(%rip), %xmm15
	addsd %xmm15, %xmm8
	subsd %xmm3, %xmm8
	divsd .LC_six(%rip), %xmm8
	mulsd %xmm14, %xmm8
	addsd %xmm8, %xmm13

	movapd %xmm11, %xmm14
	mulsd .LC_point1(%rip), %xmm14
	addsd %xmm14, %xmm12

	movapd %xmm2, %xmm8
	mulsd .LC_eleven(%rip), %xmm8
	movapd %xmm3, %xmm15
	mulsd .LC_seven(%rip), %xmm15
	subsd %xmm15, %xmm8
	movapd %xmm4, %xmm15
	mulsd .LC_two(%rip), %xmm15
	addsd %xmm15, %xmm8
	divsd .LC_six(%rip), %xmm8
	mulsd %xmm14, %xmm8
	addsd %xmm8, %xmm13

	divsd %xmm12, %xmm13

	/* Mix with the cell value. */
	movsd L_COEF(%rbp), %xmm14
	movsd .LC_one(%rip), %xmm15
	subsd %xmm14, %xmm15

	movsd L_RVAL(%rbp), %xmm12
	mulsd %xmm14, %xmm12
	movapd %xmm2, %xmm8
	mulsd %xmm15, %xmm8
	addsd %xmm8, %xmm12

	mulsd %xmm14, %xmm13
	movapd %xmm2, %xmm8
	mulsd %xmm15, %xmm8
	addsd %xmm8, %xmm13

	/* Monotonicity test. */
	movapd %xmm12, %xmm8
	subsd %xmm2, %xmm8
	movapd %xmm2, %xmm9
	subsd %xmm13, %xmm9
	mulsd %xmm9, %xmm8
	xorpd %xmm9, %xmm9
	comisd %xmm9, %xmm8
	ja .Lreconstruction_keep
	movapd %xmm2, %xmm12
	movapd %xmm2, %xmm13

.Lreconstruction_keep:
	testq %rdi, %rdi
	jne .Lcheck_pressure_floor
	maxsd L_SMALLDENS(%rbp), %xmm12
	maxsd L_SMALLDENS(%rbp), %xmm13
	jmp .Lstore_reconstructed

.Lcheck_pressure_floor:
	cmpq $32, %rdi
	jne .Lstore_reconstructed
	maxsd L_SMALLPRES(%rbp), %xmm12
	maxsd L_SMALLPRES(%rbp), %xmm13

.Lstore_reconstructed:
	movsd %xmm12, (%r11,%rdi,1)
	movsd %xmm13, 56(%r11,%rdi,1)
	addq $8, %rdi
	cmpq $56, %rdi
	jb .Lvariable_loop

	addq $56, %r9
	addq $112, %r11
	incq %r8
	leaq 2(%r12), %rax
	cmpq %rax, %r8
	jb .Lcell_loop

	/* Riemann solve and viscosity for faces 0 through n. */
	xorl %r8d, %r8d
	movq %rbx, %r9
	movq %r15, %r11

.Lface_loop:
	leaq 168(%r9), %r10

	/* Tiny-state test. */
	movsd L_TINY(%rbp), %xmm0
	xorpd %xmm2, %xmm2

	movsd (%r9), %xmm1
	comisd %xmm0, %xmm1
	jae .Ltiny_left_pressure
	comisd %xmm2, %xmm1
	ja .Lzero_flux

.Ltiny_left_pressure:
	movsd 32(%r9), %xmm1
	comisd %xmm0, %xmm1
	jae .Ltiny_right_density
	comisd %xmm2, %xmm1
	ja .Lzero_flux

.Ltiny_right_density:
	movsd (%r10), %xmm1
	comisd %xmm0, %xmm1
	jae .Ltiny_right_pressure
	comisd %xmm2, %xmm1
	ja .Lzero_flux

.Ltiny_right_pressure:
	movsd 32(%r10), %xmm1
	comisd %xmm0, %xmm1
	jae .Ltiny_test_done
	comisd %xmm2, %xmm1
	ja .Lzero_flux

.Ltiny_test_done:
	/* Left conserved vector, physical flux, and sound speed. */
	movsd (%r9), %xmm0
	movsd 8(%r9), %xmm1
	movsd 16(%r9), %xmm2
	movsd 24(%r9), %xmm3
	movsd 32(%r9), %xmm4
	movsd 48(%r9), %xmm6

	movapd %xmm1, %xmm7
	mulsd %xmm1, %xmm7
	movapd %xmm2, %xmm8
	mulsd %xmm2, %xmm8
	addsd %xmm8, %xmm7
	movapd %xmm3, %xmm8
	mulsd %xmm3, %xmm8
	addsd %xmm8, %xmm7

	movsd %xmm0, L_UL(%rbp)
	movapd %xmm0, %xmm8
	mulsd %xmm1, %xmm8
	movsd %xmm8, L_UL+8(%rbp)
	movsd %xmm8, L_FL(%rbp)

	movapd %xmm0, %xmm9
	mulsd %xmm2, %xmm9
	movsd %xmm9, L_UL+16(%rbp)
	movapd %xmm0, %xmm10
	mulsd %xmm3, %xmm10
	movsd %xmm10, L_UL+24(%rbp)

	movapd %xmm7, %xmm11
	mulsd %xmm0, %xmm11
	mulsd .LC_half(%rip), %xmm11
	addsd %xmm6, %xmm11
	movsd %xmm11, L_UL+32(%rbp)

	movapd %xmm8, %xmm9
	mulsd %xmm1, %xmm9
	addsd %xmm4, %xmm9
	movsd %xmm9, L_FL+8(%rbp)

	movapd %xmm8, %xmm9
	mulsd %xmm2, %xmm9
	movsd %xmm9, L_FL+16(%rbp)

	movapd %xmm8, %xmm9
	mulsd %xmm3, %xmm9
	movsd %xmm9, L_FL+24(%rbp)

	movapd %xmm11, %xmm9
	addsd %xmm4, %xmm9
	mulsd %xmm1, %xmm9
	movsd %xmm9, L_FL+32(%rbp)

	movsd 40(%r9), %xmm9
	mulsd %xmm4, %xmm9
	divsd %xmm0, %xmm9
	sqrtsd %xmm9, %xmm9
	movsd %xmm9, L_CL(%rbp)

	/* Right conserved vector, physical flux, and sound speed. */
	movsd (%r10), %xmm0
	movsd 8(%r10), %xmm1
	movsd 16(%r10), %xmm2
	movsd 24(%r10), %xmm3
	movsd 32(%r10), %xmm4
	movsd 48(%r10), %xmm6

	movapd %xmm1, %xmm7
	mulsd %xmm1, %xmm7
	movapd %xmm2, %xmm8
	mulsd %xmm2, %xmm8
	addsd %xmm8, %xmm7
	movapd %xmm3, %xmm8
	mulsd %xmm3, %xmm8
	addsd %xmm8, %xmm7

	movsd %xmm0, L_UR(%rbp)
	movapd %xmm0, %xmm8
	mulsd %xmm1, %xmm8
	movsd %xmm8, L_UR+8(%rbp)
	movsd %xmm8, L_FR(%rbp)

	movapd %xmm0, %xmm9
	mulsd %xmm2, %xmm9
	movsd %xmm9, L_UR+16(%rbp)
	movapd %xmm0, %xmm10
	mulsd %xmm3, %xmm10
	movsd %xmm10, L_UR+24(%rbp)

	movapd %xmm7, %xmm11
	mulsd %xmm0, %xmm11
	mulsd .LC_half(%rip), %xmm11
	addsd %xmm6, %xmm11
	movsd %xmm11, L_UR+32(%rbp)

	movapd %xmm8, %xmm9
	mulsd %xmm1, %xmm9
	addsd %xmm4, %xmm9
	movsd %xmm9, L_FR+8(%rbp)

	movapd %xmm8, %xmm9
	mulsd %xmm2, %xmm9
	movsd %xmm9, L_FR+16(%rbp)

	movapd %xmm8, %xmm9
	mulsd %xmm3, %xmm9
	movsd %xmm9, L_FR+24(%rbp)

	movapd %xmm11, %xmm9
	addsd %xmm4, %xmm9
	mulsd %xmm1, %xmm9
	movsd %xmm9, L_FR+32(%rbp)

	movsd 40(%r10), %xmm9
	mulsd %xmm4, %xmm9
	divsd %xmm0, %xmm9
	sqrtsd %xmm9, %xmm9
	movsd %xmm9, L_CR(%rbp)

	/* Davis wave-speed estimates. */
	movsd 8(%r9), %xmm0
	subsd L_CL(%rbp), %xmm0
	movsd 8(%r10), %xmm1
	subsd L_CR(%rbp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, L_SL(%rbp)

	movsd 8(%r9), %xmm0
	addsd L_CL(%rbp), %xmm0
	movsd 8(%r10), %xmm1
	addsd L_CR(%rbp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, L_SR(%rbp)

	cmpq $0, L_HYBRID(%rbp)
	je .Lnonhybrid_solver
	movq (%r14,%r8,8), %rax
	orq 8(%r14,%r8,8), %rax
	testq %rax, %rax
	jne .Lhll_solver
	jmp .Lnonhybrid_solver

.Lhll_solver:
	movsd L_SL(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	ja .Lcopy_left_flux

	movsd L_SR(%rbp), %xmm0
	comisd %xmm1, %xmm0
	jb .Lcopy_right_flux

	movsd L_SR(%rbp), %xmm6
	movsd L_SL(%rbp), %xmm7
	movapd %xmm6, %xmm5
	mulsd %xmm7, %xmm5
	subsd %xmm7, %xmm6

	xorl %edi, %edi
.Lhll_component_loop:
	movsd L_FL(%rbp,%rdi,1), %xmm0
	mulsd L_SR(%rbp), %xmm0
	movsd L_FR(%rbp,%rdi,1), %xmm1
	mulsd L_SL(%rbp), %xmm1
	subsd %xmm1, %xmm0

	movsd L_UR(%rbp,%rdi,1), %xmm2
	subsd L_UL(%rbp,%rdi,1), %xmm2
	mulsd %xmm5, %xmm2
	addsd %xmm2, %xmm0
	divsd %xmm6, %xmm0
	movsd %xmm0, (%r11,%rdi,1)

	addq $8, %rdi
	cmpq $40, %rdi
	jb .Lhll_component_loop
	jmp .Lviscosity

.Lnonhybrid_solver:
	movsd L_SL(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jae .Lcopy_left_flux

	/* Contact speed qs. */
	movsd L_SR(%rbp), %xmm2
	subsd 8(%r10), %xmm2
	movsd L_SL(%rbp), %xmm3
	subsd 8(%r9), %xmm3

	movsd L_UR+8(%rbp), %xmm0
	mulsd %xmm2, %xmm0
	movsd L_UL+8(%rbp), %xmm1
	mulsd %xmm3, %xmm1
	subsd %xmm1, %xmm0
	movsd 32(%r9), %xmm4
	subsd 32(%r10), %xmm4
	addsd %xmm4, %xmm0

	movsd (%r10), %xmm4
	mulsd %xmm2, %xmm4
	movsd (%r9), %xmm5
	mulsd %xmm3, %xmm5
	subsd %xmm5, %xmm4
	divsd %xmm4, %xmm0
	movsd %xmm0, L_QS(%rbp)

	/* Star pressure ps. */
	movapd %xmm5, %xmm6
	movsd L_QS(%rbp), %xmm7
	subsd 8(%r9), %xmm7
	mulsd %xmm7, %xmm6
	addsd 32(%r9), %xmm6
	movsd %xmm6, L_PS(%rbp)

	movsd L_QS(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jae .Luse_left_star

	movsd L_SR(%rbp), %xmm0
	comisd %xmm1, %xmm0
	jb .Lcopy_right_flux

	movq %r10, %rax
	leaq L_UR(%rbp), %rdx
	leaq L_FR(%rbp), %rcx
	movsd L_SR(%rbp), %xmm0
	movsd %xmm0, L_SS(%rbp)
	jmp .Lstar_state

.Luse_left_star:
	movq %r9, %rax
	leaq L_UL(%rbp), %rdx
	leaq L_FL(%rbp), %rcx
	movsd L_SL(%rbp), %xmm0
	movsd %xmm0, L_SS(%rbp)

.Lstar_state:
	movsd L_SS(%rbp), %xmm0
	subsd 8(%rax), %xmm0
	movsd L_SS(%rbp), %xmm1
	subsd L_QS(%rbp), %xmm1
	movapd %xmm0, %xmm2
	divsd %xmm1, %xmm2

	movsd (%rax), %xmm3
	mulsd %xmm2, %xmm3
	movsd %xmm3, L_STAR(%rbp)

	movapd %xmm3, %xmm4
	mulsd L_QS(%rbp), %xmm4
	movsd %xmm4, L_STAR+8(%rbp)

	movapd %xmm3, %xmm4
	mulsd 16(%rax), %xmm4
	movsd %xmm4, L_STAR+16(%rbp)

	movapd %xmm3, %xmm4
	mulsd 24(%rax), %xmm4
	movsd %xmm4, L_STAR+24(%rbp)

	movsd 32(%rdx), %xmm4
	mulsd %xmm2, %xmm4
	movsd L_PS(%rbp), %xmm5
	mulsd L_QS(%rbp), %xmm5
	movsd 32(%rax), %xmm6
	mulsd 8(%rax), %xmm6
	subsd %xmm6, %xmm5
	divsd %xmm1, %xmm5
	addsd %xmm5, %xmm4
	movsd %xmm4, L_STAR+32(%rbp)

	xorl %edi, %edi
.Lstar_flux_loop:
	movsd (%rcx,%rdi,1), %xmm0
	movsd L_STAR(%rbp,%rdi,1), %xmm1
	subsd (%rdx,%rdi,1), %xmm1
	mulsd L_SS(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, (%r11,%rdi,1)
	addq $8, %rdi
	cmpq $40, %rdi
	jb .Lstar_flux_loop
	jmp .Lviscosity

.Lcopy_left_flux:
	xorl %edi, %edi
.Lcopy_left_loop:
	movsd L_FL(%rbp,%rdi,1), %xmm0
	movsd %xmm0, (%r11,%rdi,1)
	addq $8, %rdi
	cmpq $40, %rdi
	jb .Lcopy_left_loop
	jmp .Lviscosity

.Lcopy_right_flux:
	xorl %edi, %edi
.Lcopy_right_loop:
	movsd L_FR(%rbp,%rdi,1), %xmm0
	movsd %xmm0, (%r11,%rdi,1)
	addq $8, %rdi
	cmpq $40, %rdi
	jb .Lcopy_right_loop
	jmp .Lviscosity

.Lzero_flux:
	xorpd %xmm0, %xmm0
	movsd %xmm0, (%r11)
	movsd %xmm0, 8(%r11)
	movsd %xmm0, 16(%r11)
	movsd %xmm0, 24(%r11)
	movsd %xmm0, 32(%r11)

.Lviscosity:
	/* Original cell A is f-1 and cell B is f. */
	leaq 3(%r8), %rax
	imulq $56, %rax, %rax
	addq %r13, %rax
	leaq 56(%rax), %rdx

	movsd 8(%rax), %xmm0
	subsd 8(%rdx), %xmm0
	xorpd %xmm1, %xmm1
	maxsd %xmm1, %xmm0
	mulsd L_CVISC(%rbp), %xmm0
	movsd %xmm0, L_VISC(%rbp)

	/* Mass. */
	movsd (%rax), %xmm1
	subsd (%rdx), %xmm1
	mulsd L_VISC(%rbp), %xmm1
	movsd (%r11), %xmm2
	addsd %xmm1, %xmm2
	movsd %xmm2, (%r11)

	/* Three momentum components. */
	movl $8, %ecx
.Lvisc_momentum_loop:
	movsd (%rax), %xmm1
	mulsd (%rax,%rcx,1), %xmm1
	movsd (%rdx), %xmm2
	mulsd (%rdx,%rcx,1), %xmm2
	subsd %xmm2, %xmm1
	mulsd L_VISC(%rbp), %xmm1
	movsd (%r11,%rcx,1), %xmm2
	addsd %xmm1, %xmm2
	movsd %xmm2, (%r11,%rcx,1)
	addq $8, %rcx
	cmpq $32, %rcx
	jb .Lvisc_momentum_loop

	/* Total-energy conserved component. */
	movsd 8(%rax), %xmm1
	mulsd 8(%rax), %xmm1
	movsd 16(%rax), %xmm2
	mulsd 16(%rax), %xmm2
	addsd %xmm2, %xmm1
	movsd 24(%rax), %xmm2
	mulsd 24(%rax), %xmm2
	addsd %xmm2, %xmm1
	mulsd (%rax), %xmm1
	mulsd .LC_half(%rip), %xmm1
	addsd 48(%rax), %xmm1

	movsd 8(%rdx), %xmm3
	mulsd 8(%rdx), %xmm3
	movsd 16(%rdx), %xmm4
	mulsd 16(%rdx), %xmm4
	addsd %xmm4, %xmm3
	movsd 24(%rdx), %xmm4
	mulsd 24(%rdx), %xmm4
	addsd %xmm4, %xmm3
	mulsd (%rdx), %xmm3
	mulsd .LC_half(%rip), %xmm3
	addsd 48(%rdx), %xmm3

	subsd %xmm3, %xmm1
	mulsd L_VISC(%rbp), %xmm1
	movsd 32(%r11), %xmm2
	addsd %xmm1, %xmm2
	movsd %xmm2, 32(%r11)

	incq %r8
	addq $112, %r9
	addq $40, %r11
	cmpq %r12, %r8
	jle .Lface_loop

	leaq -40(%rbp), %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size spark_faceflux, .-spark_faceflux
	.section .note.GNU-stack,"",@progbits
