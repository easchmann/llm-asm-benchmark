# spark_faceflux - x86-64 AT&T syntax, SysV ABI
# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                      double tiny, double smalldens, double smallpres,
#                      double cvisc, double *flux)

	.section .rodata
	.align 16
.Lc_absmask:
	.quad 0x7fffffffffffffff
	.quad 0x7fffffffffffffff
	.align 8
.Lc_0:      .double 0.0
.Lc_1:      .double 1.0
.Lc_2:      .double 2.0
.Lc_3:      .double 3.0
.Lc_4:      .double 4.0
.Lc_5:      .double 5.0
.Lc_7:      .double 7.0
.Lc_10:     .double 10.0
.Lc_11:     .double 11.0
.Lc_05:     .double 0.5
.Lc_13_12:  .double 1.0833333333333333
.Lc_1_4:    .double 0.25
.Lc_1_6:    .double 0.16666666666666666
.Lc_eps36:  .double 1e-36
.Lc_eps99:  .double 1e-99
.Lc_085:    .double 0.85
.Lc_075:    .double 0.75
.Lc_0_1:    .double 0.1
.Lc_0_6:    .double 0.6
.Lc_0_3:    .double 0.3

	.text
	.globl spark_faceflux
	.type spark_faceflux,@function
spark_faceflux:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rdi, %r12          # n
	mov %rsi, %r13           # q
	mov %rdx, %r14            # shock
	mov %rcx, %r15             # hybrid
	mov %r8, %rbx               # flux

	mov %rsp, %r10           # original rsp (post pushes)
	sub $704, %rsp
	mov %rsp, %rbp
	movsd %xmm0, 0(%rbp)     # tiny
	movsd %xmm1, 8(%rbp)      # smalldens
	movsd %xmm2, 16(%rbp)      # smallpres
	movsd %xmm3, 24(%rbp)       # cvisc
	mov %r10, 64(%rbp)           # saved rsp

	# dynamic arrays: dynsize = 128*n + 272
	mov %r12, %rax
	imul $128, %rax, %rax
	add $272, %rax
	sub %rax, %rsp
	mov %rsp, %r10

	mov %r10, 32(%rbp)          # VALBASE
	mov %r12, %rax
	add $4, %rax
	shl $3, %rax
	add %r10, %rax
	mov %rax, 40(%rbp)            # FLATBASE
	mov %r12, %rcx
	add $2, %rcx
	shl $3, %rcx
	add %rax, %rcx
	mov %rcx, 48(%rbp)              # QLBASE
	mov %r12, %rdx
	add $2, %rdx
	imul $56, %rdx, %rdx
	add %rcx, %rdx
	mov %rdx, 56(%rbp)                # QRBASE

	################## STEP 1: flattening VAL[j], j=-2..n+1 ##################
	mov 32(%rbp), %r11
	lea 112(%r13), %rax
	mov %r12, %rcx
	add $4, %rcx
.Lval_loop:
	movsd -80(%rax), %xmm0     # p_m2
	movsd -24(%rax), %xmm1      # p_m1
	movsd 32(%rax), %xmm2         # p_0
	movsd 88(%rax), %xmm3           # p_p1
	movsd 144(%rax), %xmm4             # p_p2
	movsd 40(%rax), %xmm5                # gamma_0
	movsd -48(%rax), %xmm6                 # u_m1
	movsd 64(%rax), %xmm7                    # u_p1

	movapd %xmm3, %xmm8
	subsd %xmm1, %xmm8
	andpd .Lc_absmask(%rip), %xmm8      # d

	movapd %xmm4, %xmm9
	subsd %xmm0, %xmm9
	andpd .Lc_absmask(%rip), %xmm9
	movsd .Lc_eps99(%rip), %xmm10
	maxsd %xmm9, %xmm10                   # denom

	movapd %xmm8, %xmm9
	divsd %xmm10, %xmm9                     # beta

	mulsd %xmm2, %xmm5                        # gamma0*p0
	movapd %xmm8, %xmm10
	divsd %xmm5, %xmm10                         # z

	comisd %xmm6, %xmm7
	jb .Lval_shock
	movsd .Lc_1(%rip), %xmm0
	jmp .Lval_store
.Lval_shock:
	movsd .Lc_085(%rip), %xmm1
	subsd %xmm9, %xmm1
	mulsd .Lc_10(%rip), %xmm1
	xorpd %xmm2, %xmm2
	maxsd %xmm2, %xmm1
	movsd .Lc_1(%rip), %xmm3
	minsd %xmm3, %xmm1                           # val1

	movsd .Lc_075(%rip), %xmm4
	subsd %xmm10, %xmm4
	mulsd .Lc_2(%rip), %xmm4
	minsd %xmm3, %xmm4                             # val2

	maxsd %xmm4, %xmm1
	movapd %xmm1, %xmm0
.Lval_store:
	movsd %xmm0, (%r11)
	add $8, %r11
	add $56, %rax
	dec %rcx
	jnz .Lval_loop

	################## STEP 1b: FLAT[k] = min(VAL[k..k+2]) ##################
	mov 32(%rbp), %rax
	mov 40(%rbp), %rcx
	mov %r12, %rdx
	add $2, %rdx
.Lflat_loop:
	movsd (%rax), %xmm0
	movsd 8(%rax), %xmm1
	minsd %xmm1, %xmm0
	movsd 16(%rax), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, (%rcx)
	add $8, %rax
	add $8, %rcx
	dec %rdx
	jnz .Lflat_loop

	################## STEP 2: reconstruction, c=-1..n ##################
	mov 48(%rbp), %r8          # QL write ptr
	mov 56(%rbp), %r9           # QR write ptr
	mov 40(%rbp), %r10           # FLAT read ptr
	lea 168(%r13), %r11            # cell ptr, c=-1
	mov %r12, %rcx
	add $2, %rcx
.Lcell_loop:
	movsd (%r10), %xmm0
	movsd %xmm0, 72(%rbp)        # W_FLAT

	xorq %rax, %rax
.Lvar_loop:
	movsd -112(%r11,%rax,1), %xmm0
	movsd -56(%r11,%rax,1), %xmm1
	movsd (%r11,%rax,1), %xmm2
	movsd 56(%r11,%rax,1), %xmm3
	movsd 112(%r11,%rax,1), %xmm4
	movsd %xmm2, 80(%rbp)             # W_S2

	# B1
	movapd %xmm0, %xmm5
	movsd .Lc_2(%rip), %xmm6
	mulsd %xmm1, %xmm6
	subsd %xmm6, %xmm5
	addsd %xmm2, %xmm5
	mulsd %xmm5, %xmm5
	movsd .Lc_13_12(%rip), %xmm7
	mulsd %xmm5, %xmm7

	movapd %xmm0, %xmm5
	movsd .Lc_4(%rip), %xmm6
	mulsd %xmm1, %xmm6
	subsd %xmm6, %xmm5
	movsd .Lc_3(%rip), %xmm6
	mulsd %xmm2, %xmm6
	addsd %xmm6, %xmm5
	mulsd %xmm5, %xmm5
	mulsd .Lc_1_4(%rip), %xmm5
	addsd %xmm5, %xmm7
	movsd %xmm7, 88(%rbp)              # W_B1

	# B2
	movapd %xmm1, %xmm5
	movsd .Lc_2(%rip), %xmm6
	mulsd %xmm2, %xmm6
	subsd %xmm6, %xmm5
	addsd %xmm3, %xmm5
	mulsd %xmm5, %xmm5
	movsd .Lc_13_12(%rip), %xmm7
	mulsd %xmm5, %xmm7

	movapd %xmm1, %xmm5
	subsd %xmm3, %xmm5
	mulsd %xmm5, %xmm5
	mulsd .Lc_1_4(%rip), %xmm5
	addsd %xmm5, %xmm7
	movsd %xmm7, 96(%rbp)                # W_B2

	# B3
	movapd %xmm2, %xmm5
	movsd .Lc_2(%rip), %xmm6
	mulsd %xmm3, %xmm6
	subsd %xmm6, %xmm5
	addsd %xmm4, %xmm5
	mulsd %xmm5, %xmm5
	movsd .Lc_13_12(%rip), %xmm7
	mulsd %xmm5, %xmm7

	movsd .Lc_3(%rip), %xmm5
	mulsd %xmm2, %xmm5
	movsd .Lc_4(%rip), %xmm6
	mulsd %xmm3, %xmm6
	subsd %xmm6, %xmm5
	addsd %xmm4, %xmm5
	mulsd %xmm5, %xmm5
	mulsd .Lc_1_4(%rip), %xmm5
	addsd %xmm5, %xmm7
	movsd %xmm7, 104(%rbp)                 # W_B3

	movsd 88(%rbp), %xmm5
	movsd 104(%rbp), %xmm6
	subsd %xmm6, %xmm5
	andpd .Lc_absmask(%rip), %xmm5
	movsd %xmm5, 112(%rbp)                   # W_TAU

	movsd 88(%rbp), %xmm5
	addsd .Lc_eps36(%rip), %xmm5
	movsd 112(%rbp), %xmm6
	divsd %xmm5, %xmm6
	addsd .Lc_1(%rip), %xmm6
	movsd %xmm6, 120(%rbp)                     # W_C1

	movsd 96(%rbp), %xmm5
	addsd .Lc_eps36(%rip), %xmm5
	movsd 112(%rbp), %xmm6
	divsd %xmm5, %xmm6
	addsd .Lc_1(%rip), %xmm6
	movsd %xmm6, 128(%rbp)                      # W_C2

	movsd 104(%rbp), %xmm5
	addsd .Lc_eps36(%rip), %xmm5
	movsd 112(%rbp), %xmm6
	divsd %xmm5, %xmm6
	addsd .Lc_1(%rip), %xmm6
	movsd %xmm6, 136(%rbp)                       # W_C3

	# r1,r2,r3
	movsd .Lc_2(%rip), %xmm5
	mulsd %xmm0, %xmm5
	movsd .Lc_7(%rip), %xmm6
	mulsd %xmm1, %xmm6
	subsd %xmm6, %xmm5
	movsd .Lc_11(%rip), %xmm6
	mulsd %xmm2, %xmm6
	addsd %xmm6, %xmm5
	mulsd .Lc_1_6(%rip), %xmm5
	movsd %xmm5, 144(%rbp)                         # W_R1

	xorpd %xmm6, %xmm6
	subsd %xmm1, %xmm6
	movsd .Lc_5(%rip), %xmm5
	mulsd %xmm2, %xmm5
	addsd %xmm5, %xmm6
	movsd .Lc_2(%rip), %xmm5
	mulsd %xmm3, %xmm5
	addsd %xmm5, %xmm6
	mulsd .Lc_1_6(%rip), %xmm6
	movsd %xmm6, 152(%rbp)                           # W_R2

	movsd .Lc_2(%rip), %xmm5
	mulsd %xmm2, %xmm5
	movsd .Lc_5(%rip), %xmm6
	mulsd %xmm3, %xmm6
	addsd %xmm6, %xmm5
	subsd %xmm4, %xmm5
	mulsd .Lc_1_6(%rip), %xmm5
	movsd %xmm5, 160(%rbp)                             # W_R3

	# l1,l2,l3
	xorpd %xmm5, %xmm5
	subsd %xmm0, %xmm5
	movsd .Lc_5(%rip), %xmm6
	mulsd %xmm1, %xmm6
	addsd %xmm6, %xmm5
	movsd .Lc_2(%rip), %xmm6
	mulsd %xmm2, %xmm6
	addsd %xmm6, %xmm5
	mulsd .Lc_1_6(%rip), %xmm5
	movsd %xmm5, 168(%rbp)                               # W_L1

	movsd .Lc_2(%rip), %xmm5
	mulsd %xmm1, %xmm5
	movsd .Lc_5(%rip), %xmm6
	mulsd %xmm2, %xmm6
	addsd %xmm6, %xmm5
	subsd %xmm3, %xmm5
	mulsd .Lc_1_6(%rip), %xmm5
	movsd %xmm5, 176(%rbp)                                 # W_L2

	movsd .Lc_11(%rip), %xmm5
	mulsd %xmm2, %xmm5
	movsd .Lc_7(%rip), %xmm6
	mulsd %xmm3, %xmm6
	subsd %xmm6, %xmm5
	movsd .Lc_2(%rip), %xmm6
	mulsd %xmm4, %xmm6
	addsd %xmm6, %xmm5
	mulsd .Lc_1_6(%rip), %xmm5
	movsd %xmm5, 184(%rbp)                                   # W_L3

	# right weights
	movsd 120(%rbp), %xmm5
	mulsd .Lc_0_1(%rip), %xmm5
	movsd 128(%rbp), %xmm6
	mulsd .Lc_0_6(%rip), %xmm6
	movsd 136(%rbp), %xmm7
	mulsd .Lc_0_3(%rip), %xmm7
	movsd %xmm5, %xmm8
	addsd %xmm6, %xmm8
	addsd %xmm7, %xmm8

	movsd 144(%rbp), %xmm9
	mulsd %xmm5, %xmm9
	movsd 152(%rbp), %xmm10
	mulsd %xmm6, %xmm10
	addsd %xmm10, %xmm9
	movsd 160(%rbp), %xmm10
	mulsd %xmm7, %xmm10
	addsd %xmm10, %xmm9
	divsd %xmm8, %xmm9
	movsd %xmm9, 192(%rbp)                  # W_RIGHT raw

	# left weights
	movsd 120(%rbp), %xmm5
	mulsd .Lc_0_3(%rip), %xmm5
	movsd 128(%rbp), %xmm6
	mulsd .Lc_0_6(%rip), %xmm6
	movsd 136(%rbp), %xmm7
	mulsd .Lc_0_1(%rip), %xmm7
	movsd %xmm5, %xmm8
	addsd %xmm6, %xmm8
	addsd %xmm7, %xmm8

	movsd 168(%rbp), %xmm9
	mulsd %xmm5, %xmm9
	movsd 176(%rbp), %xmm10
	mulsd %xmm6, %xmm10
	addsd %xmm10, %xmm9
	movsd 184(%rbp), %xmm10
	mulsd %xmm7, %xmm10
	addsd %xmm10, %xmm9
	divsd %xmm8, %xmm9
	movsd %xmm9, 200(%rbp)                    # W_LEFT raw

	# mix
	movsd 72(%rbp), %xmm5
	movsd 192(%rbp), %xmm6
	mulsd %xmm5, %xmm6
	movsd .Lc_1(%rip), %xmm7
	subsd %xmm5, %xmm7
	movsd 80(%rbp), %xmm8
	mulsd %xmm8, %xmm7
	addsd %xmm7, %xmm6
	movsd %xmm6, 192(%rbp)

	movsd 72(%rbp), %xmm5
	movsd 200(%rbp), %xmm6
	mulsd %xmm5, %xmm6
	movsd .Lc_1(%rip), %xmm7
	subsd %xmm5, %xmm7
	movsd 80(%rbp), %xmm8
	mulsd %xmm8, %xmm7
	addsd %xmm7, %xmm6
	movsd %xmm6, 200(%rbp)

	# monotonicity
	movsd 192(%rbp), %xmm5
	movsd 80(%rbp), %xmm6
	movapd %xmm5, %xmm7
	subsd %xmm6, %xmm7
	movapd %xmm6, %xmm8
	movsd 200(%rbp), %xmm9
	subsd %xmm9, %xmm8
	mulsd %xmm8, %xmm7
	xorpd %xmm10, %xmm10
	comisd %xmm10, %xmm7
	ja .Lmono_ok
	movsd %xmm6, 192(%rbp)
	movsd %xmm6, 200(%rbp)
.Lmono_ok:
	movsd 192(%rbp), %xmm0
	movsd %xmm0, (%r9,%rax,1)
	movsd 200(%rbp), %xmm0
	movsd %xmm0, (%r8,%rax,1)

	add $8, %rax
	cmp $56, %rax
	jl .Lvar_loop

	# clamp density/pressure
	movsd (%r9), %xmm0
	movsd 8(%rbp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, (%r9)
	movsd (%r8), %xmm0
	maxsd %xmm1, %xmm0
	movsd %xmm0, (%r8)

	movsd 32(%r9), %xmm0
	movsd 16(%rbp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, 32(%r9)
	movsd 32(%r8), %xmm0
	maxsd %xmm1, %xmm0
	movsd %xmm0, 32(%r8)

	add $56, %r8
	add $56, %r9
	add $8, %r10
	add $56, %r11
	dec %rcx
	jnz .Lcell_loop

	################## STEP 3+4: Riemann + viscosity, f=0..n ##################
	mov 56(%rbp), %r9           # QR_base -> leftptr
	mov 48(%rbp), %r10            # QL_base
	add $56, %r10                   # rightptr
	add $168, %r13                     # Aptr = q + 3*56
	mov %rbx, %rsi
	mov %r12, %rcx
	inc %rcx
.Lface_loop:
	movsd (%r9), %xmm0
	movsd %xmm0, 72(%rbp)
	movsd 8(%r9), %xmm0
	movsd %xmm0, 80(%rbp)
	movsd 16(%r9), %xmm0
	movsd %xmm0, 88(%rbp)
	movsd 24(%r9), %xmm0
	movsd %xmm0, 96(%rbp)
	movsd 32(%r9), %xmm0
	movsd %xmm0, 104(%rbp)
	movsd 40(%r9), %xmm0
	movsd %xmm0, 112(%rbp)
	movsd 48(%r9), %xmm0
	movsd %xmm0, 120(%rbp)

	movsd (%r10), %xmm0
	movsd %xmm0, 128(%rbp)
	movsd 8(%r10), %xmm0
	movsd %xmm0, 136(%rbp)
	movsd 16(%r10), %xmm0
	movsd %xmm0, 144(%rbp)
	movsd 24(%r10), %xmm0
	movsd %xmm0, 152(%rbp)
	movsd 32(%r10), %xmm0
	movsd %xmm0, 160(%rbp)
	movsd 40(%r10), %xmm0
	movsd %xmm0, 168(%rbp)
	movsd 48(%r10), %xmm0
	movsd %xmm0, 176(%rbp)

	movsd 72(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jbe .Lchk2
	comisd 0(%rbp), %xmm0
	jae .Lchk2
	jmp .Lzeroflux
.Lchk2:
	movsd 128(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jbe .Lchk3
	comisd 0(%rbp), %xmm0
	jae .Lchk3
	jmp .Lzeroflux
.Lchk3:
	movsd 104(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jbe .Lchk4
	comisd 0(%rbp), %xmm0
	jae .Lchk4
	jmp .Lzeroflux
.Lchk4:
	movsd 160(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jbe .Lmainflux
	comisd 0(%rbp), %xmm0
	jae .Lmainflux
.Lzeroflux:
	xorpd %xmm0, %xmm0
	movsd %xmm0, 448(%rbp)
	movsd %xmm0, 456(%rbp)
	movsd %xmm0, 464(%rbp)
	movsd %xmm0, 472(%rbp)
	movsd %xmm0, 480(%rbp)
	jmp .Lvisc

.Lmainflux:
	movsd 112(%rbp), %xmm0
	mulsd 104(%rbp), %xmm0
	divsd 72(%rbp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, 184(%rbp)            # csL

	movsd 168(%rbp), %xmm0
	mulsd 160(%rbp), %xmm0
	divsd 128(%rbp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, 192(%rbp)             # csR

	movsd 80(%rbp), %xmm0
	mulsd %xmm0, %xmm0
	movsd 88(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 96(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd 72(%rbp), %xmm0
	mulsd .Lc_05(%rip), %xmm0
	addsd 120(%rbp), %xmm0
	movsd %xmm0, 200(%rbp)                # EL

	movsd 136(%rbp), %xmm0
	mulsd %xmm0, %xmm0
	movsd 144(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 152(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd 128(%rbp), %xmm0
	mulsd .Lc_05(%rip), %xmm0
	addsd 176(%rbp), %xmm0
	movsd %xmm0, 208(%rbp)                  # ER

	movsd 72(%rbp), %xmm0
	movsd %xmm0, 232(%rbp)
	movsd 72(%rbp), %xmm0
	mulsd 80(%rbp), %xmm0
	movsd %xmm0, 240(%rbp)
	movsd 72(%rbp), %xmm0
	mulsd 88(%rbp), %xmm0
	movsd %xmm0, 248(%rbp)
	movsd 72(%rbp), %xmm0
	mulsd 96(%rbp), %xmm0
	movsd %xmm0, 256(%rbp)
	movsd 200(%rbp), %xmm0
	movsd %xmm0, 264(%rbp)

	movsd 128(%rbp), %xmm0
	movsd %xmm0, 272(%rbp)
	movsd 128(%rbp), %xmm0
	mulsd 136(%rbp), %xmm0
	movsd %xmm0, 280(%rbp)
	movsd 128(%rbp), %xmm0
	mulsd 144(%rbp), %xmm0
	movsd %xmm0, 288(%rbp)
	movsd 128(%rbp), %xmm0
	mulsd 152(%rbp), %xmm0
	movsd %xmm0, 296(%rbp)
	movsd 208(%rbp), %xmm0
	movsd %xmm0, 304(%rbp)

	movsd 240(%rbp), %xmm0
	movsd %xmm0, 312(%rbp)
	movsd 240(%rbp), %xmm0
	mulsd 80(%rbp), %xmm0
	addsd 104(%rbp), %xmm0
	movsd %xmm0, 320(%rbp)
	movsd 240(%rbp), %xmm0
	mulsd 88(%rbp), %xmm0
	movsd %xmm0, 328(%rbp)
	movsd 240(%rbp), %xmm0
	mulsd 96(%rbp), %xmm0
	movsd %xmm0, 336(%rbp)
	movsd 200(%rbp), %xmm0
	addsd 104(%rbp), %xmm0
	mulsd 80(%rbp), %xmm0
	movsd %xmm0, 344(%rbp)

	movsd 280(%rbp), %xmm0
	movsd %xmm0, 352(%rbp)
	movsd 280(%rbp), %xmm0
	mulsd 136(%rbp), %xmm0
	addsd 160(%rbp), %xmm0
	movsd %xmm0, 360(%rbp)
	movsd 280(%rbp), %xmm0
	mulsd 144(%rbp), %xmm0
	movsd %xmm0, 368(%rbp)
	movsd 280(%rbp), %xmm0
	mulsd 152(%rbp), %xmm0
	movsd %xmm0, 376(%rbp)
	movsd 208(%rbp), %xmm0
	addsd 160(%rbp), %xmm0
	mulsd 136(%rbp), %xmm0
	movsd %xmm0, 384(%rbp)

	movsd 80(%rbp), %xmm0
	subsd 184(%rbp), %xmm0
	movsd 136(%rbp), %xmm1
	subsd 192(%rbp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, 216(%rbp)       # SL

	movsd 80(%rbp), %xmm0
	addsd 184(%rbp), %xmm0
	movsd 136(%rbp), %xmm1
	addsd 192(%rbp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, 224(%rbp)         # SR

	testq %r15, %r15
	jz .Lnothybrid
	movq (%r14), %rax
	movq 8(%r14), %rdx
	orq %rdx, %rax
	jz .Lnothybrid
	jmp .Lhlle
.Lnothybrid:
	jmp .Lhllc

.Lhlle:
	movsd 216(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	ja .Luse_fluxL_h
	movsd 224(%rbp), %xmm0
	comisd %xmm1, %xmm0
	jb .Luse_fluxR_h

	movsd 224(%rbp), %xmm0
	movsd 216(%rbp), %xmm1
	movsd %xmm0, %xmm2
	subsd %xmm1, %xmm2
	movsd %xmm2, 432(%rbp)         # denom

	xorq %rax, %rax
.Lhlle_loop:
	movsd 312(%rbp,%rax,1), %xmm3
	mulsd 224(%rbp), %xmm3
	movsd 352(%rbp,%rax,1), %xmm4
	mulsd 216(%rbp), %xmm4
	subsd %xmm4, %xmm3
	movsd 272(%rbp,%rax,1), %xmm5
	subsd 232(%rbp,%rax,1), %xmm5
	movsd 224(%rbp), %xmm6
	mulsd 216(%rbp), %xmm6
	mulsd %xmm6, %xmm5
	addsd %xmm5, %xmm3
	divsd 432(%rbp), %xmm3
	movsd %xmm3, 448(%rbp,%rax,1)
	add $8, %rax
	cmp $40, %rax
	jl .Lhlle_loop
	jmp .Lvisc

.Luse_fluxL_h:
	movsd 312(%rbp), %xmm0
	movsd %xmm0, 448(%rbp)
	movsd 320(%rbp), %xmm0
	movsd %xmm0, 456(%rbp)
	movsd 328(%rbp), %xmm0
	movsd %xmm0, 464(%rbp)
	movsd 336(%rbp), %xmm0
	movsd %xmm0, 472(%rbp)
	movsd 344(%rbp), %xmm0
	movsd %xmm0, 480(%rbp)
	jmp .Lvisc

.Luse_fluxR_h:
	movsd 352(%rbp), %xmm0
	movsd %xmm0, 448(%rbp)
	movsd 360(%rbp), %xmm0
	movsd %xmm0, 456(%rbp)
	movsd 368(%rbp), %xmm0
	movsd %xmm0, 464(%rbp)
	movsd 376(%rbp), %xmm0
	movsd %xmm0, 472(%rbp)
	movsd 384(%rbp), %xmm0
	movsd %xmm0, 480(%rbp)
	jmp .Lvisc

.Lhllc:
	movsd 216(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jae .Luse_fluxL_h

	movsd 224(%rbp), %xmm2
	subsd 136(%rbp), %xmm2
	movsd %xmm2, %xmm3
	mulsd 128(%rbp), %xmm3
	movsd %xmm3, %xmm4
	mulsd 136(%rbp), %xmm3

	movsd 216(%rbp), %xmm5
	subsd 80(%rbp), %xmm5
	movsd %xmm5, %xmm6
	mulsd 72(%rbp), %xmm6
	movsd %xmm6, %xmm7
	mulsd 80(%rbp), %xmm6

	subsd %xmm6, %xmm3
	addsd 104(%rbp), %xmm3
	subsd 160(%rbp), %xmm3

	movsd %xmm4, %xmm0
	subsd %xmm7, %xmm0

	divsd %xmm0, %xmm3
	movsd %xmm3, 432(%rbp)        # qs

	movsd 432(%rbp), %xmm1
	subsd 80(%rbp), %xmm1
	mulsd %xmm7, %xmm1
	addsd 104(%rbp), %xmm1
	movsd %xmm1, 440(%rbp)          # ps

	xorpd %xmm2, %xmm2
	comisd %xmm2, %xmm3
	jae .Lstar_left
	movsd 224(%rbp), %xmm0
	comisd %xmm2, %xmm0
	jae .Lstar_right
	jmp .Luse_fluxR_h

.Lstar_left:
	movsd 216(%rbp), %xmm0
	movsd 80(%rbp), %xmm1
	movsd %xmm0, %xmm2
	subsd %xmm1, %xmm2
	movsd 432(%rbp), %xmm3
	movsd %xmm0, %xmm4
	subsd %xmm3, %xmm4
	movsd %xmm2, %xmm5
	divsd %xmm4, %xmm5

	movsd 72(%rbp), %xmm6
	mulsd %xmm5, %xmm6
	movsd %xmm6, 392(%rbp)

	movsd %xmm6, %xmm7
	mulsd %xmm3, %xmm7
	movsd %xmm7, 400(%rbp)

	movsd 88(%rbp), %xmm7
	mulsd 72(%rbp), %xmm7
	mulsd %xmm5, %xmm7
	movsd %xmm7, 408(%rbp)

	movsd 96(%rbp), %xmm7
	mulsd 72(%rbp), %xmm7
	mulsd %xmm5, %xmm7
	movsd %xmm7, 416(%rbp)

	movsd 200(%rbp), %xmm7
	mulsd %xmm5, %xmm7
	movsd 440(%rbp), %xmm8
	mulsd %xmm3, %xmm8
	movsd 104(%rbp), %xmm9
	mulsd %xmm1, %xmm9
	subsd %xmm9, %xmm8
	divsd %xmm4, %xmm8
	addsd %xmm8, %xmm7
	movsd %xmm7, 424(%rbp)

	xorq %rax, %rax
.Lcombine_left:
	movsd 392(%rbp,%rax,1), %xmm0
	subsd 232(%rbp,%rax,1), %xmm0
	mulsd 216(%rbp), %xmm0
	addsd 312(%rbp,%rax,1), %xmm0
	movsd %xmm0, 448(%rbp,%rax,1)
	add $8, %rax
	cmp $40, %rax
	jl .Lcombine_left
	jmp .Lvisc

.Lstar_right:
	movsd 224(%rbp), %xmm0
	movsd 136(%rbp), %xmm1
	movsd %xmm0, %xmm2
	subsd %xmm1, %xmm2
	movsd 432(%rbp), %xmm3
	movsd %xmm0, %xmm4
	subsd %xmm3, %xmm4
	movsd %xmm2, %xmm5
	divsd %xmm4, %xmm5

	movsd 128(%rbp), %xmm6
	mulsd %xmm5, %xmm6
	movsd %xmm6, 392(%rbp)

	movsd %xmm6, %xmm7
	mulsd %xmm3, %xmm7
	movsd %xmm7, 400(%rbp)

	movsd 144(%rbp), %xmm7
	mulsd 128(%rbp), %xmm7
	mulsd %xmm5, %xmm7
	movsd %xmm7, 408(%rbp)

	movsd 152(%rbp), %xmm7
	mulsd 128(%rbp), %xmm7
	mulsd %xmm5, %xmm7
	movsd %xmm7, 416(%rbp)

	movsd 208(%rbp), %xmm7
	mulsd %xmm5, %xmm7
	movsd 440(%rbp), %xmm8
	mulsd %xmm3, %xmm8
	movsd 160(%rbp), %xmm9
	mulsd %xmm1, %xmm9
	subsd %xmm9, %xmm8
	divsd %xmm4, %xmm8
	addsd %xmm8, %xmm7
	movsd %xmm7, 424(%rbp)

	xorq %rax, %rax
.Lcombine_right:
	movsd 392(%rbp,%rax,1), %xmm0
	subsd 272(%rbp,%rax,1), %xmm0
	mulsd 224(%rbp), %xmm0
	addsd 352(%rbp,%rax,1), %xmm0
	movsd %xmm0, 448(%rbp,%rax,1)
	add $8, %rax
	cmp $40, %rax
	jl .Lcombine_right
	jmp .Lvisc

.Lvisc:
	movsd (%r13), %xmm0
	movsd 8(%r13), %xmm1
	movsd 16(%r13), %xmm2
	movsd 24(%r13), %xmm3
	movsd 48(%r13), %xmm4

	movsd 56(%r13), %xmm5
	movsd 64(%r13), %xmm6
	movsd 72(%r13), %xmm7
	movsd 80(%r13), %xmm8
	movsd 104(%r13), %xmm9

	movsd %xmm1, %xmm10
	subsd %xmm6, %xmm10
	xorpd %xmm11, %xmm11
	maxsd %xmm11, %xmm10
	mulsd 24(%rbp), %xmm10
	movsd %xmm10, 568(%rbp)

	movsd %xmm0, 576(%rbp)
	movsd %xmm0, %xmm12
	mulsd %xmm1, %xmm12
	movsd %xmm12, 584(%rbp)
	movsd %xmm0, %xmm12
	mulsd %xmm2, %xmm12
	movsd %xmm12, 592(%rbp)
	movsd %xmm0, %xmm12
	mulsd %xmm3, %xmm12
	movsd %xmm12, 600(%rbp)
	movsd %xmm1, %xmm12
	mulsd %xmm1, %xmm12
	movsd %xmm2, %xmm13
	mulsd %xmm2, %xmm13
	addsd %xmm13, %xmm12
	movsd %xmm3, %xmm13
	mulsd %xmm3, %xmm13
	addsd %xmm13, %xmm12
	mulsd .Lc_05(%rip), %xmm12
	mulsd %xmm0, %xmm12
	addsd %xmm4, %xmm12
	movsd %xmm12, 608(%rbp)

	movsd %xmm5, 616(%rbp)
	movsd %xmm5, %xmm12
	mulsd %xmm6, %xmm12
	movsd %xmm12, 624(%rbp)
	movsd %xmm5, %xmm12
	mulsd %xmm7, %xmm12
	movsd %xmm12, 632(%rbp)
	movsd %xmm5, %xmm12
	mulsd %xmm8, %xmm12
	movsd %xmm12, 640(%rbp)
	movsd %xmm6, %xmm12
	mulsd %xmm6, %xmm12
	movsd %xmm7, %xmm13
	mulsd %xmm7, %xmm13
	addsd %xmm13, %xmm12
	movsd %xmm8, %xmm13
	mulsd %xmm8, %xmm13
	addsd %xmm13, %xmm12
	mulsd .Lc_05(%rip), %xmm12
	mulsd %xmm5, %xmm12
	addsd %xmm9, %xmm12
	movsd %xmm12, 648(%rbp)

	movsd 568(%rbp), %xmm14
	xorq %rax, %rax
.Lvisc_loop:
	movsd 576(%rbp,%rax,1), %xmm0
	subsd 616(%rbp,%rax,1), %xmm0
	mulsd %xmm14, %xmm0
	addsd 448(%rbp,%rax,1), %xmm0
	movsd %xmm0, (%rsi,%rax,1)
	add $8, %rax
	cmp $40, %rax
	jl .Lvisc_loop

	add $40, %rsi
	add $56, %r9
	add $56, %r10
	add $8, %r14
	add $56, %r13
	dec %rcx
	jnz .Lface_loop

	mov 64(%rbp), %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret

	.size spark_faceflux, . - spark_faceflux
