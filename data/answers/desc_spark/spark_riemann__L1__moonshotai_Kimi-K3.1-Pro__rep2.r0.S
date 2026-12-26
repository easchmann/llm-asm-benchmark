	.section .rodata
	.p2align 3
.LC_half:
	.double	0.5

	.equ	O_UL,          0
	.equ	O_UR,         40
	.equ	O_FL,         80
	.equ	O_FR,        120
	.equ	O_SL,        160
	.equ	O_SR,        168
	.equ	O_QS,        176
	.equ	O_PS,        184
	.equ	O_S,         192
	.equ	O_DL,        200
	.equ	O_HYBRID,    208
	.equ	O_LOCAL_SIZE,224

	.text
	.globl	spark_riemann
	.type	spark_riemann, @function
spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$O_LOCAL_SIZE, %rsp

	/* Preserve tiny and the non-state arguments. */
	movsd	%xmm0, %xmm15
	movq	%r8, O_HYBRID(%rsp)

	leaq	1(%rdi), %rbx		/* n+1 faces */
	leaq	56(%rsi), %r12		/* R: qm state of cell f */
	movq	%rdx, %r13		/* L: qp state of cell f-1 */
	movq	%rcx, %r14		/* &shock[f] */
	movq	%r9, %r15		/* &flux[5*f] */

.Lface_loop:
	/* Test rho_L, rho_R, p_L, p_R for 0 < x < tiny. */
	xorpd	%xmm1, %xmm1

	movsd	0(%r13), %xmm0
	comisd	%xmm1, %xmm0
	jbe	.Ltiny_check_rho_r
	comisd	%xmm15, %xmm0
	jb	.Lzero_flux

.Ltiny_check_rho_r:
	movsd	0(%r12), %xmm0
	comisd	%xmm1, %xmm0
	jbe	.Ltiny_check_p_l
	comisd	%xmm15, %xmm0
	jb	.Lzero_flux

.Ltiny_check_p_l:
	movsd	32(%r13), %xmm0
	comisd	%xmm1, %xmm0
	jbe	.Ltiny_check_p_r
	comisd	%xmm15, %xmm0
	jb	.Lzero_flux

.Ltiny_check_p_r:
	movsd	32(%r12), %xmm0
	comisd	%xmm1, %xmm0
	jbe	.Ltiny_done
	comisd	%xmm15, %xmm0
	jb	.Lzero_flux

.Ltiny_done:
	/* c_L and c_R. */
	movsd	40(%r13), %xmm0
	mulsd	32(%r13), %xmm0
	divsd	0(%r13), %xmm0
	sqrtsd	%xmm0, %xmm1

	movsd	40(%r12), %xmm0
	mulsd	32(%r12), %xmm0
	divsd	0(%r12), %xmm0
	sqrtsd	%xmm0, %xmm2

	/* SL = min(u_L-c_L, u_R-c_R). */
	movsd	8(%r13), %xmm0
	subsd	%xmm1, %xmm0
	movsd	8(%r12), %xmm3
	subsd	%xmm2, %xmm3
	minsd	%xmm3, %xmm0
	movsd	%xmm0, O_SL(%rsp)

	/* SR = max(u_L+c_L, u_R+c_R). */
	movsd	8(%r13), %xmm0
	addsd	%xmm1, %xmm0
	movsd	8(%r12), %xmm3
	addsd	%xmm2, %xmm3
	maxsd	%xmm3, %xmm0
	movsd	%xmm0, O_SR(%rsp)

	/* Construct U_L and F_L. */
	movsd	0(%r13), %xmm0		/* rho */
	movsd	8(%r13), %xmm1		/* u */
	movsd	16(%r13), %xmm2		/* v */
	movsd	24(%r13), %xmm3		/* w */
	movsd	32(%r13), %xmm4		/* p */

	movsd	%xmm0, O_UL(%rsp)
	movsd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6		/* rho*u */
	movsd	%xmm6, O_UL+8(%rsp)

	movsd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, O_UL+16(%rsp)	/* rho*v */

	movsd	%xmm0, %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, O_UL+24(%rsp)	/* rho*w */

	movsd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm2, %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm5
	movsd	%xmm3, %xmm7
	mulsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm5		/* u^2+v^2+w^2 */

	movsd	.LC_half(%rip), %xmm7
	mulsd	%xmm0, %xmm7
	mulsd	%xmm5, %xmm7
	addsd	48(%r13), %xmm7
	movsd	%xmm7, %xmm5		/* E_L */
	movsd	%xmm5, O_UL+32(%rsp)

	movsd	%xmm6, O_FL(%rsp)	/* rho*u */
	mulsd	%xmm1, %xmm6
	addsd	%xmm4, %xmm6
	movsd	%xmm6, O_FL+8(%rsp)	/* rho*u*u+p */

	movsd	O_UL+8(%rsp), %xmm6
	mulsd	%xmm2, %xmm6
	movsd	%xmm6, O_FL+16(%rsp)	/* rho*u*v */

	movsd	O_UL+8(%rsp), %xmm6
	mulsd	%xmm3, %xmm6
	movsd	%xmm6, O_FL+24(%rsp)	/* rho*u*w */

	movsd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, O_FL+32(%rsp)	/* (E+p)*u */

	/* Construct U_R and F_R. */
	movsd	0(%r12), %xmm0
	movsd	8(%r12), %xmm1
	movsd	16(%r12), %xmm2
	movsd	24(%r12), %xmm3
	movsd	32(%r12), %xmm4

	movsd	%xmm0, O_UR(%rsp)
	movsd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, O_UR+8(%rsp)

	movsd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, O_UR+16(%rsp)

	movsd	%xmm0, %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, O_UR+24(%rsp)

	movsd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm2, %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm5
	movsd	%xmm3, %xmm7
	mulsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm5

	movsd	.LC_half(%rip), %xmm7
	mulsd	%xmm0, %xmm7
	mulsd	%xmm5, %xmm7
	addsd	48(%r12), %xmm7
	movsd	%xmm7, %xmm5		/* E_R */
	movsd	%xmm5, O_UR+32(%rsp)

	movsd	%xmm6, O_FR(%rsp)
	mulsd	%xmm1, %xmm6
	addsd	%xmm4, %xmm6
	movsd	%xmm6, O_FR+8(%rsp)

	movsd	O_UR+8(%rsp), %xmm6
	mulsd	%xmm2, %xmm6
	movsd	%xmm6, O_FR+16(%rsp)

	movsd	O_UR+8(%rsp), %xmm6
	mulsd	%xmm3, %xmm6
	movsd	%xmm6, O_FR+24(%rsp)

	movsd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, O_FR+32(%rsp)

	/* Select HLLE only when hybrid is enabled at a shocked face. */
	cmpq	$0, O_HYBRID(%rsp)
	je	.Lhllc
	movq	0(%r14), %rax
	orq	8(%r14), %rax
	je	.Lhllc

	/* HLLE. */
	xorpd	%xmm1, %xmm1
	movsd	O_SL(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	ja	.Lcopy_fl		/* SL > 0 */

	movsd	O_SR(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jb	.Lcopy_fr		/* SR < 0 */

	movsd	O_SR(%rsp), %xmm6	/* SR */
	movsd	O_SL(%rsp), %xmm5	/* SL */
	movsd	%xmm6, %xmm7
	subsd	%xmm5, %xmm7		/* SR-SL */
	movsd	%xmm6, %xmm4
	mulsd	%xmm5, %xmm4		/* SR*SL */

	movsd	O_FL(%rsp), %xmm0
	mulsd	%xmm6, %xmm0
	movsd	O_FR(%rsp), %xmm1
	mulsd	%xmm5, %xmm1
	subsd	%xmm1, %xmm0
	movsd	O_UR(%rsp), %xmm1
	subsd	O_UL(%rsp), %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 0(%r15)

	movsd	O_FL+8(%rsp), %xmm0
	mulsd	%xmm6, %xmm0
	movsd	O_FR+8(%rsp), %xmm1
	mulsd	%xmm5, %xmm1
	subsd	%xmm1, %xmm0
	movsd	O_UR+8(%rsp), %xmm1
	subsd	O_UL+8(%rsp), %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 8(%r15)

	movsd	O_FL+16(%rsp), %xmm0
	mulsd	%xmm6, %xmm0
	movsd	O_FR+16(%rsp), %xmm1
	mulsd	%xmm5, %xmm1
	subsd	%xmm1, %xmm0
	movsd	O_UR+16(%rsp), %xmm1
	subsd	O_UL+16(%rsp), %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 16(%r15)

	movsd	O_FL+24(%rsp), %xmm0
	mulsd	%xmm6, %xmm0
	movsd	O_FR+24(%rsp), %xmm1
	mulsd	%xmm5, %xmm1
	subsd	%xmm1, %xmm0
	movsd	O_UR+24(%rsp), %xmm1
	subsd	O_UL+24(%rsp), %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 24(%r15)

	movsd	O_FL+32(%rsp), %xmm0
	mulsd	%xmm6, %xmm0
	movsd	O_FR+32(%rsp), %xmm1
	mulsd	%xmm5, %xmm1
	subsd	%xmm1, %xmm0
	movsd	O_UR+32(%rsp), %xmm1
	subsd	O_UL+32(%rsp), %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Ladvance

.Lhllc:
	xorpd	%xmm1, %xmm1
	movsd	O_SL(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jae	.Lcopy_fl		/* SL >= 0 */

	/* Contact-wave speed qs. */
	movsd	O_SR(%rsp), %xmm0
	subsd	8(%r12), %xmm0		/* SR-u_R */
	movsd	0(%r12), %xmm1
	mulsd	%xmm0, %xmm1		/* rho_R*(SR-u_R) */
	movsd	O_UR+8(%rsp), %xmm2
	mulsd	%xmm0, %xmm2		/* rho_R*u_R*(SR-u_R) */

	movsd	O_SL(%rsp), %xmm3
	subsd	8(%r13), %xmm3		/* SL-u_L */
	movsd	0(%r13), %xmm4
	mulsd	%xmm3, %xmm4		/* rho_L*(SL-u_L) */
	movsd	%xmm4, O_DL(%rsp)
	movsd	O_UL+8(%rsp), %xmm5
	mulsd	%xmm3, %xmm5		/* rho_L*u_L*(SL-u_L) */

	subsd	%xmm5, %xmm2
	addsd	32(%r13), %xmm2
	subsd	32(%r12), %xmm2		/* numerator */
	subsd	%xmm4, %xmm1		/* denominator */
	divsd	%xmm1, %xmm2
	movsd	%xmm2, O_QS(%rsp)

	/* Star-region pressure ps. */
	movsd	%xmm2, %xmm0
	subsd	8(%r13), %xmm0
	mulsd	O_DL(%rsp), %xmm0
	addsd	32(%r13), %xmm0
	movsd	%xmm0, O_PS(%rsp)

	xorpd	%xmm1, %xmm1
	movsd	O_QS(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jae	.Lstar_left		/* qs >= 0 */

	movsd	O_SR(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jae	.Lstar_right		/* SR >= 0 */
	jmp	.Lcopy_fr

.Lstar_left:
	movq	%r13, %r10		/* state K */
	leaq	O_UL(%rsp), %r11	/* U_K */
	leaq	O_FL(%rsp), %rdi	/* F_K */
	movsd	O_SL(%rsp), %xmm0
	movsd	%xmm0, O_S(%rsp)
	jmp	.Lstar_common

.Lstar_right:
	movq	%r12, %r10
	leaq	O_UR(%rsp), %r11
	leaq	O_FR(%rsp), %rdi
	movsd	O_SR(%rsp), %xmm0
	movsd	%xmm0, O_S(%rsp)

.Lstar_common:
	movsd	O_S(%rsp), %xmm0	/* S */
	movsd	8(%r10), %xmm1		/* u_K */
	movsd	O_QS(%rsp), %xmm3	/* qs */
	movsd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2		/* S-u_K */
	movsd	%xmm0, %xmm4
	subsd	%xmm3, %xmm4		/* d = S-qs */
	divsd	%xmm4, %xmm2		/* t = (S-u_K)/d */

	/* Mass component. */
	movsd	0(%r10), %xmm5
	mulsd	%xmm2, %xmm5
	subsd	0(%r11), %xmm5
	mulsd	%xmm0, %xmm5
	addsd	0(%rdi), %xmm5
	movsd	%xmm5, 0(%r15)

	/* X-momentum component. */
	movsd	0(%r10), %xmm5
	mulsd	%xmm2, %xmm5
	mulsd	%xmm3, %xmm5
	subsd	8(%r11), %xmm5
	mulsd	%xmm0, %xmm5
	addsd	8(%rdi), %xmm5
	movsd	%xmm5, 8(%r15)

	/* Y-momentum component. */
	movsd	0(%r10), %xmm5
	mulsd	16(%r10), %xmm5
	mulsd	%xmm2, %xmm5
	subsd	16(%r11), %xmm5
	mulsd	%xmm0, %xmm5
	addsd	16(%rdi), %xmm5
	movsd	%xmm5, 16(%r15)

	/* Z-momentum component. */
	movsd	0(%r10), %xmm5
	mulsd	24(%r10), %xmm5
	mulsd	%xmm2, %xmm5
	subsd	24(%r11), %xmm5
	mulsd	%xmm0, %xmm5
	addsd	24(%rdi), %xmm5
	movsd	%xmm5, 24(%r15)

	/* Energy component. */
	movsd	32(%r11), %xmm5
	mulsd	%xmm2, %xmm5		/* E_K*t */
	movsd	O_PS(%rsp), %xmm6
	mulsd	%xmm3, %xmm6		/* ps*qs */
	movsd	32(%r10), %xmm7
	mulsd	8(%r10), %xmm7		/* p_K*u_K */
	subsd	%xmm7, %xmm6
	divsd	%xmm4, %xmm6
	addsd	%xmm6, %xmm5		/* Us energy */
	subsd	32(%r11), %xmm5
	mulsd	%xmm0, %xmm5
	addsd	32(%rdi), %xmm5
	movsd	%xmm5, 32(%r15)
	jmp	.Ladvance

.Lzero_flux:
	xorpd	%xmm0, %xmm0
	movups	%xmm0, 0(%r15)
	movups	%xmm0, 16(%r15)
	movsd	%xmm0, 32(%r15)
	jmp	.Ladvance

.Lcopy_fl:
	movups	O_FL(%rsp), %xmm0
	movups	%xmm0, 0(%r15)
	movups	O_FL+16(%rsp), %xmm0
	movups	%xmm0, 16(%r15)
	movsd	O_FL+32(%rsp), %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Ladvance

.Lcopy_fr:
	movups	O_FR(%rsp), %xmm0
	movups	%xmm0, 0(%r15)
	movups	O_FR+16(%rsp), %xmm0
	movups	%xmm0, 16(%r15)
	movsd	O_FR+32(%rsp), %xmm0
	movsd	%xmm0, 32(%r15)

.Ladvance:
	addq	$56, %r12
	addq	$56, %r13
	addq	$8, %r14
	addq	$40, %r15
	subq	$1, %rbx
	jnz	.Lface_loop

	addq	$O_LOCAL_SIZE, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	spark_riemann, .-spark_riemann

	.section .note.GNU-stack,"",@progbits
