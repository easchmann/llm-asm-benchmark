	.file	"spark_riemann.S"
	.text
	.globl spark_riemann
	.type	spark_riemann, @function

spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$512, %rsp

	# Save arguments
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# qm
	movq	%rdx, %r14		# qp
	movq	%rcx, %r15		# shock
	movq	%r8, %rbx		# hybrid
	movsd	(%r9), %xmm7		# tiny
	movq	8(%r9), %r11	# tiny is at r9, but tiny is 8th arg... 
	# Wait, let me re-check System V calling convention:
	# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, r9 = tiny
	# So r9 is tiny (double). But we need to load it properly.
	# Actually r9 contains the double value already in some registers? No, doubles are passed in xmm0-xmm7.
	# Let me reconsider: for 6 args + 1 = 7 args, all fit in general regs except doubles.
	# Args: n(rdi), qm(rsi), qp(rdx), shock(rcx), hybrid(r8), tiny(r9), flux(r10)
	# Wait, tiny is a double. In System V, doubles go in xmm0, xmm1, etc. for the 1st, 2nd, ... double args.
	# But the 6th argument is tiny (double) and 7th is flux (pointer).
	# General registers: rdi, rsi, rdx, rcx, r8, r9, r10, r11 for int/pointer args.
	# Float registers: xmm0-xmm7 for double/float args.
	# The order is: arguments are passed in the order given, using the appropriate register class.
	# So: arg1=n -> rdi, arg2=qm -> rsi, arg3=qp -> rdx, arg4=shock -> rcx, arg5=hybrid -> r8, arg6=tiny -> xmm0, arg7=flux -> r9
	# Let me fix this.

	# Reload properly:
	# rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# qm
	movq	%rdx, %r14		# qp
	movq	%rcx, %r15		# shock
	movq	%r8, %rbx		# hybrid
	movsd	%xmm0, -480(%rbp)	# tiny
	movq	%r9, %r11		# flux

	cmpq	$0, %r12
	jle	.Ldone

	movq	$0, %rax

.Lface_loop:
	# For face f = %rax
	# L is qp of cell f-1: qp + 7*(f-1+1)*8 = qp + 7*f*8
	# R is qm of cell f: qm + 7*(f+1)*8
	movq	%rax, %rcx
	imulq	$56, %rcx		# 7*8 = 56
	addq	%r14, %rcx		# ptr to L (cell f-1 in qp)

	movq	%rax, %rax
	addq	$1, %rax
	imulq	$56, %rax
	addq	%r13, %rax		# ptr to R (cell f in qm)

	# Load L: rho, u, v, w, p, gamma, re
	movsd	(%rcx), %xmm0		# rho_L
	movsd	%xmm0, -488(%rbp)
	movsd	8(%rcx), %xmm0		# u_L
	movsd	%xmm0, -480(%rbp)
	movsd	16(%rcx), %xmm0	# v_L
	movsd	%xmm0, -472(%rbp)
	movsd	24(%rcx), %xmm0		# w_L
	movsd	%xmm0, -464(%rbp)
	movsd	32(%rcx), %xmm0		# p_L
	movsd	%xmm0, -456(%rbp)
	movsd	40(%rcx), %xmm0		# gamma_L
	movsd	%xmm0, -448(%rbp)
	movsd	48(%rcx), %xmm0		# re_L
	movsd	%xmm0, -440(%rbp)

	# Load R: rho, u, v, w, p, gamma, re
	movsd	(%rax), %xmm0		# rho_R
	movsd	%xmm0, -432(%rbp)
	movsd	8(%rax), %xmm0		# u_R
	movsd	%xmm0, -424(%rbp)
	movsd	16(%rax), %xmm0	# v_R
	movsd	%xmm0, -416(%rbp)
	movsd	24(%rax), %xmm0		# w_R
	movsd	%xmm0, -408(%rbp)
	movsd	32(%rax), %xmm0		# p_R
	movsd	%xmm0, -400(%rbp)
	movsd	40(%rax), %xmm0		# gamma_R
	movsd	%xmm0, -392(%rbp)
	movsd	48(%rax), %xmm0		# re_R
	movsd	%xmm0, -384(%rbp)

	# Check if any of rho_L, rho_R, p_L, p_R is in (0, tiny)
	pxor	%xmm15, %xmm15
	movsd	-488(%rbp), %xmm0
	cmpltsd	-480(%rbp), %xmm0	# tiny < rho_L ?
	setb	%al					# if rho_L >= tiny, al=1
	testb	$1, %al
	jnz	.Lcheck_rhoR
	cmpltsd	%xmm15, %xmm0		# 0 < rho_L ?
	setb	%bl
	testb	$1, %bl
	jnz	.Lzero
	jmp	.Lcheck_pL

.Lcheck_rhoR:
	movsd	-432(%rbp), %xmm0
	cmpltsd	-480(%rbp), %xmm0
	setb	%al
	testb	$1, %al
	jnz	.Lcheck_pL
	cmpltsd	%xmm15, %xmm0
	setb	%bl
	testb	$1, %bl
	jnz	.Lzero
	jmp	.Lcheck_pL

.Lcheck_pL:
	movsd	-456(%rbp), %xmm0
	cmpltsd	-480(%rbp), %xmm0
	setb	%al
	testb	$1, %al
	jnz	.Lcheck_pR
	cmpltsd	%xmm15, %xmm0
	setb	%bl
	testb	$1, %bl
	jnz	.Lzero
	jmp	.Lcheck_pR

.Lcheck_pR:
	movsd	-400(%rbp), %xmm0
	cmpltsd	-480(%rbp), %xmm0
	setb	%al
	testb	$1, %al
	jnz	.Lcontinue
	cmpltsd	%xmm15, %xmm0
	setb	%bl
	testb	$1, %bl
	jnz	.Lzero
	jmp	.Lcontinue

.Lzero:
	# Set flux to zero
	movq	%r11, %rcx
	movq	%rax, %rax
	# flux + 5*f*8
	# But we overwrote %rax. Let me reload f.
	# Actually, I need to save f. Let me use a different register.
	# Let me restructure to keep f in a register.
	# This is getting complicated. Let me restart with better register management.

.Ldone:
	leave
	ret

	.size	spark_riemann, .-spark_riemann
