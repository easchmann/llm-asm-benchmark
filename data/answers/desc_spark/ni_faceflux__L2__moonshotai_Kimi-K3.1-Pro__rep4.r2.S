	.text
	.p2align 4

	.equ L_TINY,       0
	.equ L_SMALLDENS,  8
	.equ L_SMALLPRES, 16
	.equ L_CVISC,     24
	.equ L_CELL,      32
	.equ L_QC,        40
	.equ L_F,         48

	.equ L_QM2,       64
	.equ L_QM1,       72
	.equ L_Q0,        80
	.equ L_QP1,       88
	.equ L_QP2,       96
	.equ L_B1,       104
	.equ L_B2,       112
	.equ L_B3,       120
	.equ L_TAU,      128
	.equ L_P1,       136
	.equ L_P2,       144
	.equ L_P3,       152
	.equ L_M1,       160
	.equ L_M2,       168
	.equ L_M3,       176
	.equ L_AP1,      184
	.equ L_AP2,      192
	.equ L_AP3,      200
	.equ L_AM1,      208
	.equ L_AM2,      216
	.equ L_AM3,      224
	.equ L_RPLUS,    240
	.equ L_RMINUS,   248

	.equ L_PREV,     256
	.equ L_CURQP,    320
	.equ L_CURQM,    384
	.equ L_VL,       448
	.equ L_VR,       512
	.equ L_FL,       576
	.equ L_FR,       624
	.equ L_UL,       672
	.equ L_UR,       720
	.equ L_US,       768
	.equ L_FRES,     816

	.equ S_RL,       864
	.equ S_UXL,      872
	.equ S_VYL,      880
	.equ S_WZL,      888
	.equ S_PL,       896
	.equ S_GAML,     904
	.equ S_EL,       912
	.equ S_SNDL,     920
	.equ S_RR,       928
	.equ S_UXR,      936
	.equ S_VYR,      944
	.equ S_WZR,      952
	.equ S_PR,       960
	.equ S_GAMR,     968
	.equ S_ER,       976
	.equ S_SNDR,     984
	.equ S_SL,       992
	.equ S_SR,      1000
	.equ S_QS,      1008
	.equ S_PS,      1016
	.equ S_NL,      1024
	.equ S_DL,      1032
	.equ S_NR,      1040
	.equ S_DR,      1048
	.equ S_NU,      1056
	.equ L_TMP0,    1064
	.equ L_TMP1,    1072
	.equ L_TMP2,    1080

	.equ LOCAL_SIZE, 1280

	.globl ni_faceflux
	.type ni_faceflux, @function
ni_faceflux:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $LOCAL_SIZE, %rsp

	movq %rdi, %r15                 /* n */
	movq %rsi, %r14                 /* q */
	movq %rdx, %r13                 /* shock */
	movq %r8,  %r12                 /* current output face */
	movq %rcx, %rbx                 /* hybrid */
	vmovsd %xmm0, L_TINY(%rsp)
	vmovsd %xmm1, L_SMALLDENS(%rsp)
	vmovsd %xmm2, L_SMALLPRES(%rsp)
	vmovsd %xmm3, L_CVISC(%rsp)

	/* Reconstruct cells -1 through n.  QC points at cell C. */
	movq $-1, L_CELL(%rsp)
	leaq 112(%r14), %rax
	movq %rax, L_QC(%rsp)

.Lcell_loop:
	movq L_QC(%rsp), %rax

	/* Delta p and the pressure-based flattening parameter b. */
	vmovsd 88(%rax), %xmm0
	vsubsd -24(%rax), %xmm0, %xmm0
	vandpd C_ABSMASK(%rip), %xmm0, %xmm0
	vmovsd %xmm0, L_TAU(%rsp)

	vmovsd 144(%rax), %xmm1
	vsubsd -80(%rax), %xmm1, %xmm1
	vandpd C_ABSMASK(%rip), %xmm1, %xmm1
	vmovsd C_ETA(%rip), %xmm2
	vmaxsd %xmm1, %xmm2, %xmm2
	vmovsd L_TAU(%rsp), %xmm3
	vdivsd %xmm2, %xmm3, %xmm3
	vmovsd %xmm3, L_B1(%rsp)

	/* Z = Delta p / (gamma_C p_C). */
	vmovsd 32(%rax), %xmm4
	vmulsd 40(%rax), %xmm4, %xmm4
	vmovsd L_TAU(%rsp), %xmm5
	vdivsd %xmm4, %xmm5, %xmm5
	vmovsd %xmm5, L_B2(%rsp)

	/* a = max(0,min(1,(0.85-b)/0.1)). */
	vmovsd C_085(%rip), %xmm0
	vsubsd L_B1(%rsp), %xmm0, %xmm0
	vdivsd C_01(%rip), %xmm0, %xmm0
	vminsd C_ONE(%rip), %xmm0, %xmm0
	vxorpd %xmm1, %xmm1, %xmm1
	vmaxsd %xmm1, %xmm0, %xmm0
	vmovsd %xmm0, L_AP1(%rsp)

	/* Pressure flattening is used only when u[C+1] < u[C]. */
	vmovsd 64(%rax), %xmm0
	vcomisd 8(%rax), %xmm0
	jb .Lflatten_compress
	vmovsd C_ONE(%rip), %xmm0
	vmovsd %xmm0, L_F(%rsp)
	jmp .Lreconstruct_start

.Lflatten_compress:
	vmovsd C_075(%rip), %xmm0
	vsubsd L_B2(%rsp), %xmm0, %xmm0
	vdivsd C_HALF(%rip), %xmm0, %xmm0
	vminsd C_ONE(%rip), %xmm0, %xmm0
	vmaxsd L_AP1(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_F(%rsp)

.Lreconstruct_start:
	movq L_QC(%rsp), %r9
	xorl %r10d, %r10d

.Lvariable_loop:
	vmovsd -112(%r9,%r10,1), %xmm0
	vmovsd %xmm0, L_QM2(%rsp)
	vmovsd -56(%r9,%r10,1), %xmm0
	vmovsd %xmm0, L_QM1(%rsp)
	vmovsd 0(%r9,%r10,1), %xmm0
	vmovsd %xmm0, L_Q0(%rsp)
	vmovsd 56(%r9,%r10,1), %xmm0
	vmovsd %xmm0, L_QP1(%rsp)
	vmovsd 112(%r9,%r10,1), %xmm0
	vmovsd %xmm0, L_QP2(%rsp)

	/* beta1 */
	vmovsd L_QM1(%rsp), %xmm0
	vaddsd %xmm0, %xmm0, %xmm0
	vmovsd L_QM2(%rsp), %xmm1
	vsubsd %xmm0, %xmm1, %xmm1
	vaddsd L_Q0(%rsp), %xmm1, %xmm1
	vmulsd %xmm1, %xmm1, %xmm1
	vmulsd C_1312(%rip), %xmm1, %xmm1

	vmovsd L_QM1(%rsp), %xmm2
	vmulsd C_4(%rip), %xmm2, %xmm2
	vmovsd L_QM2(%rsp), %xmm3
	vsubsd %xmm2, %xmm3, %xmm3
	vmovsd L_Q0(%rsp), %xmm2
	vmulsd C_3(%rip), %xmm2, %xmm2
	vaddsd %xmm2, %xmm3, %xmm3
	vmulsd %xmm3, %xmm3, %xmm3
	vmulsd C_QUARTER(%rip), %xmm3, %xmm3
	vaddsd %xmm3, %xmm1, %xmm1
	vmovsd %xmm1, L_B1(%rsp)

	/* beta2 */
	vmovsd L_Q0(%rsp), %xmm0
	vaddsd %xmm0, %xmm0, %xmm0
	vmovsd L_QM1(%rsp), %xmm1
	vsubsd %xmm0, %xmm1, %xmm1
	vaddsd L_QP1(%rsp), %xmm1, %xmm1
	vmulsd %xmm1, %xmm1, %xmm1
	vmulsd C_1312(%rip), %xmm1, %xmm1

	vmovsd L_QM1(%rsp), %xmm2
	vsubsd L_QP1(%rsp), %xmm2, %xmm2
	vmulsd %xmm2, %xmm2, %xmm2
	vmulsd C_QUARTER(%rip), %xmm2, %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	vmovsd %xmm1, L_B2(%rsp)

	/* beta3 */
	vmovsd L_QP1(%rsp), %xmm0
	vaddsd %xmm0, %xmm0, %xmm0
	vmovsd L_Q0(%rsp), %xmm1
	vsubsd %xmm0, %xmm1, %xmm1
	vaddsd L_QP2(%rsp), %xmm1, %xmm1
	vmulsd %xmm1, %xmm1, %xmm1
	vmulsd C_1312(%rip), %xmm1, %xmm1

	vmovsd L_Q0(%rsp), %xmm2
	vmulsd C_3(%rip), %xmm2, %xmm2
	vmovsd L_QP1(%rsp), %xmm3
	vmulsd C_4(%rip), %xmm3, %xmm3
	vsubsd %xmm3, %xmm2, %xmm2
	vaddsd L_QP2(%rsp), %xmm2, %xmm2
	vmulsd %xmm2, %xmm2, %xmm2
	vmulsd C_QUARTER(%rip), %xmm2, %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	vmovsd %xmm1, L_B3(%rsp)

	/* tau5 = abs(beta1-beta3) */
	vmovsd L_B1(%rsp), %xmm0
	vsubsd L_B3(%rsp), %xmm0, %xmm0
	vandpd C_ABSMASK(%rip), %xmm0, %xmm0
	vmovsd %xmm0, L_TAU(%rsp)

	/* P1 */
	vmovsd L_QM2(%rsp), %xmm0
	vmulsd C_THIRD(%rip), %xmm0, %xmm0
	vmovsd L_QM1(%rsp), %xmm1
	vmulsd C_76(%rip), %xmm1, %xmm1
	vsubsd %xmm1, %xmm0, %xmm0
	vmovsd L_Q0(%rsp), %xmm1
	vmulsd C_116(%rip), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd %xmm0, L_P1(%rsp)

	/* P2 */
	vmovsd L_QP1(%rsp), %xmm0
	vmulsd C_THIRD(%rip), %xmm0, %xmm0
	vmovsd L_QM1(%rsp), %xmm1
	vmulsd C_16(%rip), %xmm1, %xmm1
	vsubsd %xmm1, %xmm0, %xmm0
	vmovsd L_Q0(%rsp), %xmm1
	vmulsd C_56(%rip), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd %xmm0, L_P2(%rsp)

	/* P3 */
	vmovsd L_Q0(%rsp), %xmm0
	vmulsd C_THIRD(%rip), %xmm0, %xmm0
	vmovsd L_QP1(%rsp), %xmm1
	vmulsd C_56(%rip), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd L_QP2(%rsp), %xmm1
	vmulsd C_16(%rip), %xmm1, %xmm1
	vsubsd %xmm1, %xmm0, %xmm0
	vmovsd %xmm0, L_P3(%rsp)

	/* M1 */
	vmovsd L_QM1(%rsp), %xmm0
	vmulsd C_56(%rip), %xmm0, %xmm0
	vmovsd L_QM2(%rsp), %xmm1
	vmulsd C_16(%rip), %xmm1, %xmm1
	vsubsd %xmm1, %xmm0, %xmm0
	vmovsd L_Q0(%rsp), %xmm1
	vmulsd C_THIRD(%rip), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd %xmm0, L_M1(%rsp)

	/* M2 */
	vmovsd L_QM1(%rsp), %xmm0
	vmulsd C_THIRD(%rip), %xmm0, %xmm0
	vmovsd L_Q0(%rsp), %xmm1
	vmulsd C_56(%rip), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd L_QP1(%rsp), %xmm1
	vmulsd C_16(%rip), %xmm1, %xmm1
	vsubsd %xmm1, %xmm0, %xmm0
	vmovsd %xmm0, L_M2(%rsp)

	/* M3 */
	vmovsd L_Q0(%rsp), %xmm0
	vmulsd C_116(%rip), %xmm0, %xmm0
	vmovsd L_QP1(%rsp), %xmm1
	vmulsd C_76(%rip), %xmm1, %xmm1
	vsubsd %xmm1, %xmm0, %xmm0
	vmovsd L_QP2(%rsp), %xmm1
	vmulsd C_THIRD(%rip), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd %xmm0, L_M3(%rsp)

	/* Unnormalized weights for stencil 1. */
	vmovsd L_B1(%rsp), %xmm0
	vaddsd C_EPSW(%rip), %xmm0, %xmm0
	vmovsd L_TAU(%rsp), %xmm1
	vdivsd %xmm0, %xmm1, %xmm1
	vaddsd C_ONE(%rip), %xmm1, %xmm1
	vmovsd C_01(%rip), %xmm2
	vmulsd %xmm1, %xmm2, %xmm2
	vmovsd %xmm2, L_AP1(%rsp)
	vmovsd C_03(%rip), %xmm2
	vmulsd %xmm1, %xmm2, %xmm2
	vmovsd %xmm2, L_AM1(%rsp)

	/* Stencil 2. */
	vmovsd L_B2(%rsp), %xmm0
	vaddsd C_EPSW(%rip), %xmm0, %xmm0
	vmovsd L_TAU(%rsp), %xmm1
	vdivsd %xmm0, %xmm1, %xmm1
	vaddsd C_ONE(%rip), %xmm1, %xmm1
	vmovsd C_06(%rip), %xmm2
	vmulsd %xmm1, %xmm2, %xmm2
	vmovsd %xmm2, L_AP2(%rsp)
	vmovsd %xmm2, L_AM2(%rsp)

	/* Stencil 3. */
	vmovsd L_B3(%rsp), %xmm0
	vaddsd C_EPSW(%rip), %xmm0, %xmm0
	vmovsd L_TAU(%rsp), %xmm1
	vdivsd %xmm0, %xmm1, %xmm1
	vaddsd C_ONE(%rip), %xmm1, %xmm1
	vmovsd C_03(%rip), %xmm2
	vmulsd %xmm1, %xmm2, %xmm2
	vmovsd %xmm2, L_AP3(%rsp)
	vmovsd C_01(%rip), %xmm2
	vmulsd %xmm1, %xmm2, %xmm2
	vmovsd %xmm2, L_AM3(%rsp)

	/* Sum_k omega+_k P_k, with the common division done last. */
	vmovsd L_AP1(%rsp), %xmm3
	vaddsd L_AP2(%rsp), %xmm3, %xmm3
	vaddsd L_AP3(%rsp), %xmm3, %xmm3
	vmovsd L_AP1(%rsp), %xmm0
	vmulsd L_P1(%rsp), %xmm0, %xmm0
	vmovsd L_AP2(%rsp), %xmm1
	vmulsd L_P2(%rsp), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd L_AP3(%rsp), %xmm1
	vmulsd L_P3(%rsp), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vdivsd %xmm3, %xmm0, %xmm0
	vmovsd %xmm0, L_RPLUS(%rsp)

	/* Sum_k omega-_k M_k. */
	vmovsd L_AM1(%rsp), %xmm3
	vaddsd L_AM2(%rsp), %xmm3, %xmm3
	vaddsd L_AM3(%rsp), %xmm3, %xmm3
	vmovsd L_AM1(%rsp), %xmm0
	vmulsd L_M1(%rsp), %xmm0, %xmm0
	vmovsd L_AM2(%rsp), %xmm1
	vmulsd L_M2(%rsp), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd L_AM3(%rsp), %xmm1
	vmulsd L_M3(%rsp), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vdivsd %xmm3, %xmm0, %xmm0
	vmovsd %xmm0, L_RMINUS(%rsp)

	/* Blend with q0 using the flattening factor. */
	vmovsd L_F(%rsp), %xmm4
	vmovsd C_ONE(%rip), %xmm5
	vsubsd %xmm4, %xmm5, %xmm5

	vmovsd L_RPLUS(%rsp), %xmm0
	vmulsd %xmm4, %xmm0, %xmm0
	vmovsd L_Q0(%rsp), %xmm1
	vmulsd %xmm5, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0

	vmovsd L_RMINUS(%rsp), %xmm2
	vmulsd %xmm4, %xmm2, %xmm2
	vmovsd L_Q0(%rsp), %xmm1
	vmulsd %xmm5, %xmm1, %xmm1
	vaddsd %xmm1, %xmm2, %xmm2

	/* Monotonicity safeguard. */
	vmovsd %xmm0, %xmm0, %xmm3
	vsubsd L_Q0(%rsp), %xmm3, %xmm3
	vmovsd L_Q0(%rsp), %xmm6
	vsubsd %xmm2, %xmm6, %xmm6
	vmulsd %xmm6, %xmm3, %xmm3
	vxorpd %xmm7, %xmm7, %xmm7
	vcomisd %xmm7, %xmm3
	jbe .Lreconstruction_fallback

	vmovsd %xmm0, L_CURQP(%rsp,%r10,1)
	vmovsd %xmm2, L_CURQM(%rsp,%r10,1)
	jmp .Lnext_variable

.Lreconstruction_fallback:
	vmovsd L_Q0(%rsp), %xmm0
	vmovsd %xmm0, L_CURQP(%rsp,%r10,1)
	vmovsd %xmm0, L_CURQM(%rsp,%r10,1)

.Lnext_variable:
	addq $8, %r10
	cmpq $56, %r10
	jne .Lvariable_loop

	/* Cell -1 has no preceding Q+ state pair for a face solve. */
	movq L_CELL(%rsp), %rax
	cmpq $-1, %rax
	je .Ladvance_cell

.Lface_begin:
	/* V_L = Q+_(C-1), V_R = Q-_C. */
	xorl %eax, %eax
.Lstate_copy:
	vmovsd L_PREV(%rsp,%rax,1), %xmm0
	vmovsd %xmm0, L_VL(%rsp,%rax,1)
	vmovsd L_CURQM(%rsp,%rax,1), %xmm0
	vmovsd %xmm0, L_VR(%rsp,%rax,1)
	addq $8, %rax
	cmpq $56, %rax
	jne .Lstate_copy

	/* Density and pressure floors. */
	vmovsd L_VL(%rsp), %xmm0
	vmaxsd L_SMALLDENS(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_VL(%rsp)
	vmovsd L_VR(%rsp), %xmm0
	vmaxsd L_SMALLDENS(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_VR(%rsp)
	vmovsd L_VL+32(%rsp), %xmm0
	vmaxsd L_SMALLPRES(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_VL+32(%rsp)
	vmovsd L_VR+32(%rsp), %xmm0
	vmaxsd L_SMALLPRES(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_VR+32(%rsp)

	vmovsd L_VL(%rsp), %xmm0
	vmovsd %xmm0, S_RL(%rsp)
	vmovsd L_VL+8(%rsp), %xmm0
	vmovsd %xmm0, S_UXL(%rsp)
	vmovsd L_VL+16(%rsp), %xmm0
	vmovsd %xmm0, S_VYL(%rsp)
	vmovsd L_VL+24(%rsp), %xmm0
	vmovsd %xmm0, S_WZL(%rsp)
	vmovsd L_VL+32(%rsp), %xmm0
	vmovsd %xmm0, S_PL(%rsp)
	vmovsd L_VL+40(%rsp), %xmm0
	vmovsd %xmm0, S_GAML(%rsp)

	vmovsd L_VR(%rsp), %xmm0
	vmovsd %xmm0, S_RR(%rsp)
	vmovsd L_VR+8(%rsp), %xmm0
	vmovsd %xmm0, S_UXR(%rsp)
	vmovsd L_VR+16(%rsp), %xmm0
	vmovsd %xmm0, S_VYR(%rsp)
	vmovsd L_VR+24(%rsp), %xmm0
	vmovsd %xmm0, S_WZR(%rsp)
	vmovsd L_VR+32(%rsp), %xmm0
	vmovsd %xmm0, S_PR(%rsp)
	vmovsd L_VR+40(%rsp), %xmm0
	vmovsd %xmm0, S_GAMR(%rsp)

	/* The floors make all four quantities strictly positive. */
	vmovsd S_RL(%rsp), %xmm0
	vcomisd L_TINY(%rsp), %xmm0
	jb .Lzero_riemann
	vmovsd S_PL(%rsp), %xmm0
	vcomisd L_TINY(%rsp), %xmm0
	jb .Lzero_riemann
	vmovsd S_RR(%rsp), %xmm0
	vcomisd L_TINY(%rsp), %xmm0
	jb .Lzero_riemann
	vmovsd S_PR(%rsp), %xmm0
	vcomisd L_TINY(%rsp), %xmm0
	jb .Lzero_riemann

	/* Sound speeds. */
	vmovsd S_GAML(%rsp), %xmm0
	vmulsd S_PL(%rsp), %xmm0, %xmm0
	vdivsd S_RL(%rsp), %xmm0, %xmm0
	vsqrtsd %xmm0, %xmm0, %xmm0
	vmovsd %xmm0, S_SNDL(%rsp)

	vmovsd S_GAMR(%rsp), %xmm0
	vmulsd S_PR(%rsp), %xmm0, %xmm0
	vdivsd S_RR(%rsp), %xmm0, %xmm0
	vsqrtsd %xmm0, %xmm0, %xmm0
	vmovsd %xmm0, S_SNDR(%rsp)

	/* Signal speeds. */
	vmovsd S_UXL(%rsp), %xmm0
	vsubsd S_SNDL(%rsp), %xmm0, %xmm0
	vmovsd S_UXR(%rsp), %xmm1
	vsubsd S_SNDR(%rsp), %xmm1, %xmm1
	vminsd %xmm1, %xmm0, %xmm0
	vmovsd %xmm0, S_SL(%rsp)

	vmovsd S_UXL(%rsp), %xmm0
	vaddsd S_SNDL(%rsp), %xmm0, %xmm0
	vmovsd S_UXR(%rsp), %xmm1
	vaddsd S_SNDR(%rsp), %xmm1, %xmm1
	vmaxsd %xmm1, %xmm0, %xmm0
	vmovsd %xmm0, S_SR(%rsp)

	/* Total energies. */
	vmovsd S_UXL(%rsp), %xmm0
	vmulsd %xmm0, %xmm0, %xmm0
	vmovsd S_VYL(%rsp), %xmm1
	vmulsd %xmm1, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd S_WZL(%rsp), %xmm1
	vmulsd %xmm1, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd S_RL(%rsp), %xmm1
	vmulsd C_HALF(%rip), %xmm1, %xmm1
	vmulsd %xmm1, %xmm0, %xmm0
	vaddsd L_VL+48(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, S_EL(%rsp)

	vmovsd S_UXR(%rsp), %xmm0
	vmulsd %xmm0, %xmm0, %xmm0
	vmovsd S_VYR(%rsp), %xmm1
	vmulsd %xmm1, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd S_WZR(%rsp), %xmm1
	vmulsd %xmm1, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd S_RR(%rsp), %xmm1
	vmulsd C_HALF(%rip), %xmm1, %xmm1
	vmulsd %xmm1, %xmm0, %xmm0
	vaddsd L_VR+48(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, S_ER(%rsp)

	/* Left conserved state and physical flux. */
	vmovsd S_RL(%rsp), %xmm0
	vmovsd %xmm0, L_UL(%rsp)
	vmulsd S_UXL(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_TMP0(%rsp)
	vmovsd %xmm0, L_UL+8(%rsp)
	vmovsd %xmm0, L_FL(%rsp)

	vmovsd S_RL(%rsp), %xmm1
	vmulsd S_VYL(%rsp), %xmm1, %xmm1
	vmovsd %xmm1, L_UL+16(%rsp)
	vmovsd S_RL(%rsp), %xmm1
	vmulsd S_WZL(%rsp), %xmm1, %xmm1
	vmovsd %xmm1, L_UL+24(%rsp)
	vmovsd S_EL(%rsp), %xmm1
	vmovsd %xmm1, L_UL+32(%rsp)

	vmovsd L_TMP0(%rsp), %xmm0
	vmulsd S_UXL(%rsp), %xmm0, %xmm0
	vaddsd S_PL(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_FL+8(%rsp)
	vmovsd L_TMP0(%rsp), %xmm0
	vmulsd S_VYL(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_FL+16(%rsp)
	vmovsd L_TMP0(%rsp), %xmm0
	vmulsd S_WZL(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_FL+24(%rsp)
	vmovsd S_EL(%rsp), %xmm0
	vaddsd S_PL(%rsp), %xmm0, %xmm0
	vmulsd S_UXL(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_FL+32(%rsp)

	/* Right conserved state and physical flux. */
	vmovsd S_RR(%rsp), %xmm0
	vmovsd %xmm0, L_UR(%rsp)
	vmulsd S_UXR(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_TMP0(%rsp)
	vmovsd %xmm0, L_UR+8(%rsp)
	vmovsd %xmm0, L_FR(%rsp)

	vmovsd S_RR(%rsp), %xmm1
	vmulsd S_VYR(%rsp), %xmm1, %xmm1
	vmovsd %xmm1, L_UR+16(%rsp)
	vmovsd S_RR(%rsp), %xmm1
	vmulsd S_WZR(%rsp), %xmm1, %xmm1
	vmovsd %xmm1, L_UR+24(%rsp)
	vmovsd S_ER(%rsp), %xmm1
	vmovsd %xmm1, L_UR+32(%rsp)

	vmovsd L_TMP0(%rsp), %xmm0
	vmulsd S_UXR(%rsp), %xmm0, %xmm0
	vaddsd S_PR(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_FR+8(%rsp)
	vmovsd L_TMP0(%rsp), %xmm0
	vmulsd S_VYR(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_FR+16(%rsp)
	vmovsd L_TMP0(%rsp), %xmm0
	vmulsd S_WZR(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_FR+24(%rsp)
	vmovsd S_ER(%rsp), %xmm0
	vaddsd S_PR(%rsp), %xmm0, %xmm0
	vmulsd S_UXR(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_FR+32(%rsp)

	/* Use HLLE instead of HLLC only at marked hybrid shocks. */
	testq %rbx, %rbx
	jz .Lhllc_entry
	movq L_CELL(%rsp), %rax
	movq (%r13,%rax,8), %rcx
	orq 8(%r13,%rax,8), %rcx
	jz .Lhllc_entry

	vxorpd %xmm1, %xmm1, %xmm1
	vmovsd S_SL(%rsp), %xmm0
	vcomisd %xmm1, %xmm0
	ja .Lselect_FL
	vmovsd S_SR(%rsp), %xmm0
	vcomisd %xmm1, %xmm0
	jb .Lselect_FR

	/* Central HLLE flux. */
	vmovsd S_SR(%rsp), %xmm0
	vsubsd S_SL(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_TMP0(%rsp)
	vmovsd S_SR(%rsp), %xmm0
	vmulsd S_SL(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_TMP1(%rsp)

	xorl %eax, %eax
.Lhlle_loop:
	vmovsd S_SR(%rsp), %xmm0
	vmulsd L_FL(%rsp,%rax,1), %xmm0, %xmm0
	vmovsd S_SL(%rsp), %xmm1
	vmulsd L_FR(%rsp,%rax,1), %xmm1, %xmm1
	vsubsd %xmm1, %xmm0, %xmm0
	vmovsd L_UR(%rsp,%rax,1), %xmm2
	vsubsd L_UL(%rsp,%rax,1), %xmm2, %xmm2
	vmulsd L_TMP1(%rsp), %xmm2, %xmm2
	vaddsd %xmm2, %xmm0, %xmm0
	vdivsd L_TMP0(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_FRES(%rsp,%rax,1)
	addq $8, %rax
	cmpq $40, %rax
	jne .Lhlle_loop
	jmp .Lviscosity

.Lhllc_entry:
	vxorpd %xmm1, %xmm1, %xmm1
	vmovsd S_SL(%rsp), %xmm0
	vcomisd %xmm1, %xmm0
	jae .Lselect_FL

	/* N_L = S_L-u_L and N_R = S_R-u_R. */
	vmovsd S_SL(%rsp), %xmm0
	vsubsd S_UXL(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, S_NL(%rsp)
	vmovsd S_SR(%rsp), %xmm0
	vsubsd S_UXR(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, S_NR(%rsp)

	/* Contact speed q*. */
	vmovsd S_RR(%rsp), %xmm0
	vmulsd S_UXR(%rsp), %xmm0, %xmm0
	vmulsd S_NR(%rsp), %xmm0, %xmm0
	vmovsd S_RL(%rsp), %xmm1
	vmulsd S_UXL(%rsp), %xmm1, %xmm1
	vmulsd S_NL(%rsp), %xmm1, %xmm1
	vsubsd %xmm1, %xmm0, %xmm0
	vaddsd S_PL(%rsp), %xmm0, %xmm0
	vsubsd S_PR(%rsp), %xmm0, %xmm0

	vmovsd S_RR(%rsp), %xmm2
	vmulsd S_NR(%rsp), %xmm2, %xmm2
	vmovsd S_RL(%rsp), %xmm3
	vmulsd S_NL(%rsp), %xmm3, %xmm3
	vsubsd %xmm3, %xmm2, %xmm2
	vdivsd %xmm2, %xmm0, %xmm0
	vmovsd %xmm0, S_QS(%rsp)

	/* p*. */
	vmovsd S_RL(%rsp), %xmm0
	vmulsd S_NL(%rsp), %xmm0, %xmm0
	vmovsd S_QS(%rsp), %xmm1
	vsubsd S_UXL(%rsp), %xmm1, %xmm1
	vmulsd %xmm1, %xmm0, %xmm0
	vaddsd S_PL(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, S_PS(%rsp)

	/* D_L and D_R. */
	vmovsd S_SL(%rsp), %xmm0
	vsubsd S_QS(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, S_DL(%rsp)
	vmovsd S_SR(%rsp), %xmm0
	vsubsd S_QS(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, S_DR(%rsp)

	vxorpd %xmm1, %xmm1, %xmm1
	vmovsd S_QS(%rsp), %xmm0
	vcomisd %xmm1, %xmm0
	jae .Lhllc_left
	vmovsd S_SR(%rsp), %xmm0
	vcomisd %xmm1, %xmm0
	jae .Lhllc_right
	jmp .Lselect_FR

.Lhllc_left:
	/* U*_L. */
	vmovsd S_RL(%rsp), %xmm0
	vmulsd S_NL(%rsp), %xmm0, %xmm0
	vdivsd S_DL(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_US(%rsp)

	vmovsd %xmm0, %xmm0, %xmm1
	vmulsd S_QS(%rsp), %xmm1, %xmm1
	vmovsd %xmm1, L_US+8(%rsp)
	vmovsd %xmm0, %xmm0, %xmm1
	vmulsd S_VYL(%rsp), %xmm1, %xmm1
	vmovsd %xmm1, L_US+16(%rsp)
	vmovsd %xmm0, %xmm0, %xmm1
	vmulsd S_WZL(%rsp), %xmm1, %xmm1
	vmovsd %xmm1, L_US+24(%rsp)

	vmovsd S_EL(%rsp), %xmm1
	vmulsd S_NL(%rsp), %xmm1, %xmm1
	vmovsd S_PS(%rsp), %xmm2
	vmulsd S_QS(%rsp), %xmm2, %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	vmovsd S_PL(%rsp), %xmm2
	vmulsd S_UXL(%rsp), %xmm2, %xmm2
	vsubsd %xmm2, %xmm1, %xmm1
	vdivsd S_DL(%rsp), %xmm1, %xmm1
	vmovsd %xmm1, L_US+32(%rsp)

	xorl %eax, %eax
.Lhllc_left_flux:
	vmovsd L_US(%rsp,%rax,1), %xmm0
	vsubsd L_UL(%rsp,%rax,1), %xmm0, %xmm0
	vmulsd S_SL(%rsp), %xmm0, %xmm0
	vaddsd L_FL(%rsp,%rax,1), %xmm0, %xmm0
	vmovsd %xmm0, L_FRES(%rsp,%rax,1)
	addq $8, %rax
	cmpq $40, %rax
	jne .Lhllc_left_flux
	jmp .Lviscosity

.Lhllc_right:
	/* U*_R. */
	vmovsd S_RR(%rsp), %xmm0
	vmulsd S_NR(%rsp), %xmm0, %xmm0
	vdivsd S_DR(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, L_US(%rsp)

	vmovsd %xmm0, %xmm0, %xmm1
	vmulsd S_QS(%rsp), %xmm1, %xmm1
	vmovsd %xmm1, L_US+8(%rsp)
	vmovsd %xmm0, %xmm0, %xmm1
	vmulsd S_VYR(%rsp), %xmm1, %xmm1
	vmovsd %xmm1, L_US+16(%rsp)
	vmovsd %xmm0, %xmm0, %xmm1
	vmulsd S_WZR(%rsp), %xmm1, %xmm1
	vmovsd %xmm1, L_US+24(%rsp)

	vmovsd S_ER(%rsp), %xmm1
	vmulsd S_NR(%rsp), %xmm1, %xmm1
	vmovsd S_PS(%rsp), %xmm2
	vmulsd S_QS(%rsp), %xmm2, %xmm2
	vaddsd %xmm2, %xmm1, %xmm1
	vmovsd S_PR(%rsp), %xmm2
	vmulsd S_UXR(%rsp), %xmm2, %xmm2
	vsubsd %xmm2, %xmm1, %xmm1
	vdivsd S_DR(%rsp), %xmm1, %xmm1
	vmovsd %xmm1, L_US+32(%rsp)

	xorl %eax, %eax
.Lhllc_right_flux:
	vmovsd L_US(%rsp,%rax,1), %xmm0
	vsubsd L_UR(%rsp,%rax,1), %xmm0, %xmm0
	vmulsd S_SR(%rsp), %xmm0, %xmm0
	vaddsd L_FR(%rsp,%rax,1), %xmm0, %xmm0
	vmovsd %xmm0, L_FRES(%rsp,%rax,1)
	addq $8, %rax
	cmpq $40, %rax
	jne .Lhllc_right_flux
	jmp .Lviscosity

.Lselect_FL:
	xorl %eax, %eax
.Lselect_FL_loop:
	vmovsd L_FL(%rsp,%rax,1), %xmm0
	vmovsd %xmm0, L_FRES(%rsp,%rax,1)
	addq $8, %rax
	cmpq $40, %rax
	jne .Lselect_FL_loop
	jmp .Lviscosity

.Lselect_FR:
	xorl %eax, %eax
.Lselect_FR_loop:
	vmovsd L_FR(%rsp,%rax,1), %xmm0
	vmovsd %xmm0, L_FRES(%rsp,%rax,1)
	addq $8, %rax
	cmpq $40, %rax
	jne .Lselect_FR_loop
	jmp .Lviscosity

.Lzero_riemann:
	vxorpd %xmm0, %xmm0, %xmm0
	vmovsd %xmm0, L_FRES(%rsp)
	vmovsd %xmm0, L_FRES+8(%rsp)
	vmovsd %xmm0, L_FRES+16(%rsp)
	vmovsd %xmm0, L_FRES+24(%rsp)
	vmovsd %xmm0, L_FRES+32(%rsp)

.Lviscosity:
	/* QC points to unreconstructed cell B=C; A=C-1 is 56 bytes earlier. */
	movq L_QC(%rsp), %rax

	/* nu = cvisc * max(u_A-u_B,0). */
	vmovsd -48(%rax), %xmm0
	vsubsd 8(%rax), %xmm0, %xmm0
	vxorpd %xmm1, %xmm1, %xmm1
	vmaxsd %xmm1, %xmm0, %xmm0
	vmulsd L_CVISC(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, S_NU(%rsp)

	/* E^v_A. */
	vmovsd -48(%rax), %xmm0
	vmulsd %xmm0, %xmm0, %xmm0
	vmovsd -40(%rax), %xmm1
	vmulsd %xmm1, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd -32(%rax), %xmm1
	vmulsd %xmm1, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd -56(%rax), %xmm2
	vmulsd C_HALF(%rip), %xmm2, %xmm2
	vmulsd %xmm2, %xmm0, %xmm0
	vaddsd -8(%rax), %xmm0, %xmm0
	vmovsd %xmm0, L_TMP0(%rsp)

	/* E^v_B. */
	vmovsd 8(%rax), %xmm0
	vmulsd %xmm0, %xmm0, %xmm0
	vmovsd 16(%rax), %xmm1
	vmulsd %xmm1, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd 24(%rax), %xmm1
	vmulsd %xmm1, %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd 0(%rax), %xmm2
	vmulsd C_HALF(%rip), %xmm2, %xmm2
	vmulsd %xmm2, %xmm0, %xmm0
	vaddsd 48(%rax), %xmm0, %xmm0
	vmovsd %xmm0, L_TMP1(%rsp)

	/* Mass flux plus nu*(rho_A-rho_B). */
	vmovsd -56(%rax), %xmm1
	vsubsd 0(%rax), %xmm1, %xmm1
	vmulsd S_NU(%rsp), %xmm1, %xmm1
	vaddsd L_FRES(%rsp), %xmm1, %xmm1
	vmovsd %xmm1, 0(%r12)

	/* X-momentum flux plus nu*(rho_A*u_A-rho_B*u_B). */
	vmovsd -56(%rax), %xmm0
	vmulsd -48(%rax), %xmm0, %xmm0
	vmovsd 0(%rax), %xmm1
	vmulsd 8(%rax), %xmm1, %xmm1
	vsubsd %xmm1, %xmm0, %xmm0
	vmulsd S_NU(%rsp), %xmm0, %xmm0
	vaddsd L_FRES+8(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, 8(%r12)

	vmovsd L_FRES+16(%rsp), %xmm0
	vmovsd %xmm0, 16(%r12)
	vmovsd L_FRES+24(%rsp), %xmm0
	vmovsd %xmm0, 24(%r12)

	/* Energy flux plus nu*(E^v_A-E^v_B). */
	vmovsd L_TMP0(%rsp), %xmm0
	vsubsd L_TMP1(%rsp), %xmm0, %xmm0
	vmulsd S_NU(%rsp), %xmm0, %xmm0
	vaddsd L_FRES+32(%rsp), %xmm0, %xmm0
	vmovsd %xmm0, 32(%r12)

	addq $40, %r12

.Ladvance_cell:
	/* Q+_C becomes the left state for the next face. */
	xorl %eax, %eax
.Lsave_plus_loop:
	vmovsd L_CURQP(%rsp,%rax,1), %xmm0
	vmovsd %xmm0, L_PREV(%rsp,%rax,1)
	addq $8, %rax
	cmpq $56, %rax
	jne .Lsave_plus_loop

	movq L_CELL(%rsp), %rax
	incq %rax
	movq %rax, L_CELL(%rsp)
	addq $56, L_QC(%rsp)
	cmpq %r15, %rax
	jle .Lcell_loop

	vzeroupper
	addq $LOCAL_SIZE, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
	.size ni_faceflux, .-ni_faceflux

	.section .rodata
	.p2align 4
C_ABSMASK:
	.quad 0x7fffffffffffffff
	.quad 0x7fffffffffffffff

	.p2align 3
C_ETA:
	.double 1.0e-99
C_EPSW:
	.double 1.0e-36
C_085:
	.double 0.85
C_075:
	.double 0.75
C_01:
	.double 0.1
C_03:
	.double 0.3
C_06:
	.double 0.6
C_ONE:
	.double 1.0
C_HALF:
	.double 0.5
C_QUARTER:
	.double 0.25
C_3:
	.double 3.0
C_4:
	.double 4.0
C_1312:
	.double 1.0833333333333333333333333333333333
C_THIRD:
	.double 0.3333333333333333333333333333333333
C_16:
	.double 0.1666666666666666666666666666666667
C_56:
	.double 0.8333333333333333333333333333333333
C_76:
	.double 1.1666666666666666666666666666666667
C_116:
	.double 1.8333333333333333333333333333333333

	.section .note.GNU-stack,"",@progbits
