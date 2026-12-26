# ===========================================================================
#  mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
#
#      E[ni x nj] = A[ni x nk] * B[nk x nj]
#      F[nj x nl] = C[nj x nm] * D[nm x nl]
#      G[ni x nl] = E[ni x nj] * F[nj x nl]          (all row-major, double)
#
#  Every pass has the same shape   O[R x C] = L[R x K] * M[K x C]
#  with a row stride of L  sL = 8*K  and a row stride of M and O  sM = sO = 8*C.
#
#        pass   R     C     K     L   M   O
#         1    ni    nj    nk    A   B   E
#         2    nj    nl    nm    C   D   F
#         3    ni    nl    nj    E   F   G
#
#  The three passes are three instantiations of the same code (MMPASS), so no
#  function is ever called.  Vectorisation: AVX2, 4-wide doubles.  The inner
#  (k) loop runs upwards, i.e. every lane accumulates k = 0,1,...,K-1 exactly
#  in the order of the C reference.  FMA is used (vfmadd231pd); replacing it by
#  vmulpd + vaddpd gives a bit identical result to a non-contracting compiler.
#
#  Bug fixes relative to the earlier plan are noted in the comments below.
# ===========================================================================

	.text

# ---------------------------------------------------------------------------
#  MMPASS suf, Rs, Cs, Ks, Ls, Ms, Os
#    suf  : unique suffix for the labels of this pass
#    Rs   : frame slot holding R = number of rows of L and of O
#    Cs   : frame slot holding C = number of columns of M and of O
#    Ks   : frame slot holding K = columns of L = rows of M
#    Ls   : frame slot holding the base pointer of L
#    Ms   : frame slot holding the base pointer of M
#    Os   : frame slot holding the base pointer of O
#
#  Register map of the kernel (frame offsets are relative to %rsp):
#    %r14 = L base      %r15 = M base      %rbp = O row base (O + rb*sM)
#    %r12 = rb (row block counter)        %r13 = j (column counter)
#    %rdi = sL          %rsi = sM          %rbx = K
#    %r8..%r11 = l0..l3 (row pointers of a 4-row tile)
#    %rax = k, %rcx = running M pointer, %rdx = pointer of the output tile
# ---------------------------------------------------------------------------
	.macro	MMPASS suf, Rs, Cs, Ks, Ls, Ms, Os

	# ---------------- per-pass setup ----------------
	movq	\Ls(%rsp), %r14
	movq	%r14, 0x90(%rsp)		# L base
	movq	\Ms(%rsp), %r15
	movq	%r15, 0x98(%rsp)		# M base
	movq	\Os(%rsp), %rax
	movq	%rax, 0xA0(%rsp)		# O base
	movq	\Rs(%rsp), %rax
	movq	%rax, 0x60(%rsp)		# R
	movq	\Cs(%rsp), %rdx
	movq	%rdx, 0x68(%rsp)		# C (columns)
	movq	\Ks(%rsp), %rbx
	movq	%rbx, 0x70(%rsp)		# K
	leaq	(,%rbx,8), %rdi			# sL = 8*K
	movq	%rdi, 0x78(%rsp)
	leaq	(,%rdx,8), %rsi			# sM = 8*C
	movq	%rsi, 0x80(%rsp)
	andq	$-4, %rdx
	movq	%rdx, 0x88(%rsp)		# colClean = C & ~3
	cmpq	$4, 0x68(%rsp)
	jl	.Lsc_\suf			# C < 4  ->  scalar path

	# ================= rows in blocks of four =================
	xorl	%r12d, %r12d			# rb = 0
.Lr4_\suf:
	movq	0x60(%rsp), %rax
	subq	$4, %rax			# R - 4
	cmpq	%r12, %rax
	jl	.Lr1_\suf			# fewer than 4 rows left
	movq	%r14, %r8
	movq	%r12, %rax
	imulq	%rdi, %rax			# rb*sL
	addq	%rax, %r8			# l0
	leaq	(%r8,%rdi), %r9			# l1
	leaq	(%r9,%rdi), %r10		# l2
	leaq	(%r10,%rdi), %r11		# l3
	movq	0xA0(%rsp), %rbp
	movq	%r12, %rax
	imulq	%rsi, %rax			# rb*sM
	addq	%rax, %rbp			# oRow = O + rb*sM
	xorl	%r13d, %r13d			# j = 0

	# ---- columns: tiles 4x8 ----
.Lc4_\suf:
	leaq	8(%r13), %rax
	movq	0x88(%rsp), %rcx
	cmpq	%rcx, %rax
	ja	.Lc4e_\suf			# j+8 > colClean
	# ---- tile 4 x 8, columns j .. j+7 ----
	leaq	(%r15,%r13,8), %rcx		# &M[0][j]
	leaq	(%rbp,%r13,8), %rdx		# &O[rb][j]
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
	xorl	%eax, %eax
	testq	%rbx, %rbx
	jz	.Lk42e_\suf
.Lk42_\suf:
	vmovupd	(%rcx), %ymm8
	vmovupd	32(%rcx), %ymm9
	vbroadcastsd	(%r8,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm0
	vfmadd231pd	%ymm9, %ymm10, %ymm1
	vbroadcastsd	(%r9,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm2
	vfmadd231pd	%ymm9, %ymm10, %ymm3
	vbroadcastsd	(%r10,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm4
	vfmadd231pd	%ymm9, %ymm10, %ymm5
	vbroadcastsd	(%r11,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm6
	vfmadd231pd	%ymm9, %ymm10, %ymm7
	incq	%rax
	addq	%rsi, %rcx
	cmpq	%rbx, %rax
	jl	.Lk42_\suf
.Lk42e_\suf:
	leaq	(%rdx,%rsi), %rcx
	vmovupd	%ymm0, (%rdx)
	vmovupd	%ymm1, 32(%rdx)
	vmovupd	%ymm2, (%rcx)
	vmovupd	%ymm3, 32(%rcx)
	leaq	(%rcx,%rsi), %rax
	vmovupd	%ymm4, (%rax)
	vmovupd	%ymm5, 32(%rax)
	leaq	(%rax,%rsi), %rax
	vmovupd	%ymm6, (%rax)
	vmovupd	%ymm7, 32(%rax)
	addq	$8, %r13
	jmp	.Lc4_\suf

	# ---- one 4-wide tile inside the clean region ----
	# (plan fix: the tile is placed at column j, which is colClean-4 whenever
	#  such a tile is needed; the previous phrasing ran the same tile twice)
.Lc4e_\suf:
	leaq	4(%r13), %rax
	movq	0x88(%rsp), %rcx
	cmpq	%rcx, %rax
	ja	.Lc4t_\suf			# j+4 > colClean
	# ---- tile 4 x 4, columns j .. j+3 ----
	leaq	(%r15,%r13,8), %rcx
	leaq	(%rbp,%r13,8), %rdx
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xorl	%eax, %eax
	testq	%rbx, %rbx
	jz	.Lk41ae_\suf
.Lk41a_\suf:
	vmovupd	(%rcx), %ymm8
	vbroadcastsd	(%r8,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm0
	vbroadcastsd	(%r9,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm1
	vbroadcastsd	(%r10,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm2
	vbroadcastsd	(%r11,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm3
	incq	%rax
	addq	%rsi, %rcx
	cmpq	%rbx, %rax
	jl	.Lk41a_\suf
.Lk41ae_\suf:
	leaq	(%rdx,%rsi), %rcx
	vmovupd	%ymm0, (%rdx)
	vmovupd	%ymm1, (%rcx)
	leaq	(%rcx,%rsi), %rax
	vmovupd	%ymm2, (%rax)
	leaq	(%rax,%rsi), %rax
	vmovupd	%ymm3, (%rax)

	# ---- overlapping tail tile if C is not a multiple of 4 ----
	# it covers the columns C-4 .. C-1 and stays completely inside the row,
	# because C >= 4 here.
.Lc4t_\suf:
	movq	0x68(%rsp), %rax
	andl	$3, %eax
	jz	.Lr4n_\suf
	movq	0x68(%rsp), %r13
	subq	$4, %r13			# j = C - 4
	# ---- tile 4 x 4, columns C-4 .. C-1 ----
	leaq	(%r15,%r13,8), %rcx
	leaq	(%rbp,%r13,8), %rdx
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xorl	%eax, %eax
	testq	%rbx, %rbx
	jz	.Lk41be_\suf
.Lk41b_\suf:
	vmovupd	(%rcx), %ymm8
	vbroadcastsd	(%r8,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm0
	vbroadcastsd	(%r9,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm1
	vbroadcastsd	(%r10,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm2
	vbroadcastsd	(%r11,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm3
	incq	%rax
	addq	%rsi, %rcx
	cmpq	%rbx, %rax
	jl	.Lk41b_\suf
.Lk41be_\suf:
	leaq	(%rdx,%rsi), %rcx
	vmovupd	%ymm0, (%rdx)
	vmovupd	%ymm1, (%rcx)
	leaq	(%rcx,%rsi), %rax
	vmovupd	%ymm2, (%rax)
	leaq	(%rax,%rsi), %rax
	vmovupd	%ymm3, (%rax)

.Lr4n_\suf:
	addq	$4, %r12
	jmp	.Lr4_\suf

	# ================= remaining 1..3 rows =================
.Lr1_\suf:
	movq	0x60(%rsp), %r12
	andq	$-4, %r12			# rb = R & ~3
.Lr1l_\suf:
	movq	0x60(%rsp), %rax
	cmpq	%r12, %rax
	jle	.Lpdone_\suf			# rb >= R
	movq	%r14, %r8
	movq	%r12, %rax
	imulq	%rdi, %rax
	addq	%rax, %r8			# l0
	movq	0xA0(%rsp), %rbp
	movq	%r12, %rax
	imulq	%rsi, %rax
	addq	%rax, %rbp			# oRow
	xorl	%r13d, %r13d

.Lc1_\suf:
	leaq	8(%r13), %rax
	movq	0x88(%rsp), %rcx
	cmpq	%rcx, %rax
	ja	.Lc1e_\suf
	# ---- tile 1 x 8, columns j .. j+7 ----
	leaq	(%r15,%r13,8), %rcx
	leaq	(%rbp,%r13,8), %rdx
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	xorl	%eax, %eax
	testq	%rbx, %rbx
	jz	.Lk12e_\suf
.Lk12_\suf:
	vmovupd	(%rcx), %ymm8
	vmovupd	32(%rcx), %ymm9
	vbroadcastsd	(%r8,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm0
	vfmadd231pd	%ymm9, %ymm10, %ymm1
	incq	%rax
	addq	%rsi, %rcx
	cmpq	%rbx, %rax
	jl	.Lk12_\suf
.Lk12e_\suf:
	vmovupd	%ymm0, (%rdx)
	vmovupd	%ymm1, 32(%rdx)
	addq	$8, %r13
	jmp	.Lc1_\suf

.Lc1e_\suf:
	leaq	4(%r13), %rax
	movq	0x88(%rsp), %rcx
	cmpq	%rcx, %rax
	ja	.Lc1t_\suf
	# ---- tile 1 x 4, columns j .. j+3 ----
	leaq	(%r15,%r13,8), %rcx
	leaq	(%rbp,%r13,8), %rdx
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
	testq	%rbx, %rbx
	jz	.Lk11ae_\suf
.Lk11a_\suf:
	vmovupd	(%rcx), %ymm8
	vbroadcastsd	(%r8,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm0
	incq	%rax
	addq	%rsi, %rcx
	cmpq	%rbx, %rax
	jl	.Lk11a_\suf
.Lk11ae_\suf:
	vmovupd	%ymm0, (%rdx)

.Lc1t_\suf:
	movq	0x68(%rsp), %rax
	andl	$3, %eax
	jz	.Lr1n_\suf
	movq	0x68(%rsp), %r13
	subq	$4, %r13			# j = C - 4
	# ---- tile 1 x 4, columns C-4 .. C-1 ----
	leaq	(%r15,%r13,8), %rcx
	leaq	(%rbp,%r13,8), %rdx
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
	testq	%rbx, %rbx
	jz	.Lk11be_\suf
.Lk11b_\suf:
	vmovupd	(%rcx), %ymm8
	vbroadcastsd	(%r8,%rax,8), %ymm10
	vfmadd231pd	%ymm8, %ymm10, %ymm0
	incq	%rax
	addq	%rsi, %rcx
	cmpq	%rbx, %rax
	jl	.Lk11b_\suf
.Lk11be_\suf:
	vmovupd	%ymm0, (%rdx)

.Lr1n_\suf:
	incq	%r12
	jmp	.Lr1l_\suf

	# ============================================================
	#  scalar path, used when the whole output is narrower than one
	#  vector (C = 1, 2 or 3).  Only in-array elements are touched.
	# ============================================================
.Lsc_\suf:
	xorl	%r12d, %r12d			# i = 0
.Lsi_\suf:
	movq	0x60(%rsp), %rax
	cmpq	%r12, %rax
	jle	.Lpdone_\suf			# i >= R
	movq	%r14, %r8
	movq	%r12, %rax
	imulq	0x78(%rsp), %rax		# i*sL
	addq	%rax, %r8			# &L[i][0]
	movq	0xA0(%rsp), %rbp
	movq	%r12, %rax
	imulq	0x80(%rsp), %rax		# i*sM
	addq	%rax, %rbp			# &O[i][0]
	xorl	%r13d, %r13d			# j = 0
.Lsj_\suf:
	movq	0x68(%rsp), %rax
	cmpq	%r13, %rax
	jle	.Lsi2_\suf			# j >= C
	movq	%r15, %rcx
	leaq	(%rcx,%r13,8), %rcx		# &M[0][j]
	vxorpd	%xmm0, %xmm0, %xmm0
	xorl	%eax, %eax			# k = 0
	testq	%rbx, %rbx
	jz	.Lskend_\suf
.Lsk_\suf:
	vmovsd	(%r8,%rax,8), %xmm1		# L[i][k]
	vmovsd	(%rcx), %xmm2			# M[k][j]
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	addq	0x80(%rsp), %rcx		# &M[k+1][j]
	cmpq	%rbx, %rax
	jl	.Lsk_\suf
.Lskend_\suf:
	vmovsd	%xmm0, (%rbp,%r13,8)		# O[i][j]
	incq	%r13
	jmp	.Lsj_\suf
.Lsi2_\suf:
	incq	%r12
	jmp	.Lsi_\suf

.Lpdone_\suf:
	.endm
# ---------------------------------------------------------------------------


	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$0xC0, %rsp

	# ---- copy the arguments into the local frame ----
	movq	%rdi, 0x38(%rsp)		# ni
	movq	%rsi, 0x40(%rsp)		# nj
	movq	%rdx, 0x48(%rsp)		# nk
	movq	%rcx, 0x50(%rsp)		# nl
	movq	%r8,  0x58(%rsp)		# nm
	movq	%r9,  0x20(%rsp)		# E
	movq	0xF8(%rsp), %rax		# pushed regs (0x30) + frame (0xC0) + 8
	movq	%rax, 0x00(%rsp)		# A
	movq	0x100(%rsp), %rax
	movq	%rax, 0x08(%rsp)		# B
	movq	0x108(%rsp), %rax
	movq	%rax, 0x28(%rsp)		# F
	movq	0x110(%rsp), %rax
	movq	%rax, 0x10(%rsp)		# C
	movq	0x118(%rsp), %rax
	movq	%rax, 0x18(%rsp)		# D
	movq	0x120(%rsp), %rax
	movq	%rax, 0x30(%rsp)		# G

	# ---- pass 1:  E[ni x nj] = A[ni x nk] * B[nk x nj] ----
	MMPASS	1, 0x38, 0x40, 0x48, 0x00, 0x08, 0x20

	# ---- pass 2:  F[nj x nl] = C[nj x nm] * D[nm x nl] ----
	MMPASS	2, 0x40, 0x50, 0x58, 0x10, 0x18, 0x28

	# ---- pass 3:  G[ni x nl] = E[ni x nj] * F[nj x nl] ----
	MMPASS	3, 0x38, 0x50, 0x40, 0x20, 0x28, 0x30

	vzeroupper
	addq	$0xC0, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
