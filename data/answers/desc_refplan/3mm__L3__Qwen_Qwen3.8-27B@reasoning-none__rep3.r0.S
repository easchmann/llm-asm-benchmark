	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %rbx
	pushq   %rbp
	pushq   %r10
	pushq   %r11
	movq    72(%rsp),  %r12     # A
	movq    80(%rsp),  %r13     # B
	movq    88(%rsp),  %rbx     # F
	movq    96(%rsp),  %r14     # C
	movq    104(%rsp), %r15     # D
	movq    112(%rsp), %r10     # G
	movq    %r9,    %r11         # E

	# ===== P1: E = A*B =====
	movq    $0, %rbp
	.Lp1_i:
	cmpq    %rdi, %rbp
	jge     .Lp2
	# E row base = r11 + rbp*rsi*8
	movq    %rbp, %rax
	imulq   %rsi, %rax
	salq    $3, %rax
	leaq    (%r11,%rax), %rax
	movq    %rax, %rcx          # rcx = E row ptr
	# Zero: vec
	movq    %rsi, %rax
	shrq    $2, %rax
	sall    $2, %rax            # rax = vlim
	vpxor   %ymm0, %ymm0, %ymm0
	movq    %rcx, %r8
	.Lp1_zv:
	cmpq    $0, %rax
	jle     .Lp1_zs
	vmovups %ymm0, (%r8)
	addq    $32, %r8
	subq    $4, %rax
	jg      .Lp1_zv
	.Lp1_zs:
	movq    %rsi, %rax
	movq    %rsi, %rcx
	shrq    $2, %rcx
	sall    $2, %rcx
	subq    %rcx, %rax          # rax = scalar count
	.Lp1_zsl:
	cmpq    $0, %rax
	jle     .Lp1_k
	movq    $0, (%r8)
	addq    $8, %r8
	decq    %rax
	jg      .Lp1_zsl
	.Lp1_k:
	movq    $0, %rax
	movq    %r13, %r8           # B ptr (row 0)
	# A row base = r12 + rbp*rdx*8
	movq    %rbp, %rcx
	imulq   %rdx, %rcx
	salq    $3, %rcx
	leaq    (%r12,%rcx), %rcx   # rcx = A row ptr
	.Lp1_kl:
	cmpq    %rdx, %rax
	jge     .Lp1_in
	# broadcast A[rbp][rax]
	vbroadcastsd (%rcx,%rax,8), %ymm0
	# j loop
	movq    %r11, %r12          # no, r12 is A. 
