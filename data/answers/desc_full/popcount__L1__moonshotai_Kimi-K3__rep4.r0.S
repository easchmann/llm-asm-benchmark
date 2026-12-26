	.file	"popcount.S"
	.text
	.p2align	4
	.globl	popcount
	.type	popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n, rsi = a, rdx = counts
popcount:
	pushq	%rbx
	xorl	%eax, %eax			# i = 0
	movq	%rdi, %rcx
	andq	$-4, %rcx			# limit for the 4-wide vector loop
	je	.Ltail

	vmovdqa	.LC0(%rip), %ymm5		# nibble popcount LUT (both lanes)
	vmovdqa	.LC1(%rip), %ymm6		# 0x0f0f... mask
	vpxor	%ymm7, %ymm7, %ymm7		# zero
	.p2align	4
.Lvec_loop:
	vmovdqu	(%rsi,%rax,8), %ymm0		# 4 qwords from a
	vpand	%ymm6, %ymm0, %ymm1		# low nibbles
	vpsrlw	$4, %ymm0, %ymm2
	vpand	%ymm6, %ymm2, %ymm2		# high nibbles
	vpshufb	%ymm1, %ymm5, %ymm1		# popcount of low nibbles
	vpshufb	%ymm2, %ymm5, %ymm2		# popcount of high nibbles
	vpaddb	%ymm2, %ymm1, %ymm1		# per-byte popcounts (0..8)
	vpsadbw	%ymm7, %ymm1, %ymm1		# sum each group of 8 bytes
	vmovdqu	%ymm1, (%rdx,%rax,8)		# 4 qword counts
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lvec_loop
	vzeroupper

.Ltail:
	cmpq	%rdi, %rax
	jae	.Ldone
	movabsq	$0x5555555555555555, %r8
	movabsq	$0x3333333333333333, %r9
	movabsq	$0x0f0f0f0f0f0f0f0f, %r10
	movabsq	$0x0101010101010101, %r11
	.p2align	4
.Ltail_loop:
	movq	(%rsi,%rax,8), %rcx
	movq	%rcx, %rbx
	shrq	$1, %rbx
	andq	%r8, %rbx
	subq	%rbx, %rcx			# 2-bit partial sums
	movq	%rcx, %rbx
	shrq	$2, %rbx
	andq	%r9, %rcx
	andq	%r9, %rbx
	addq	%rbx, %rcx			# 4-bit partial sums
	movq	%rcx, %rbx
	shrq	$4, %rbx
	addq	%rbx, %rcx
	andq	%r10, %rcx			# 8-bit partial sums
	imulq	%r11, %rcx			# sum bytes into top byte
	shrq	$56, %rcx
	movq	%rcx, (%rdx,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Ltail_loop

.Ldone:
	popq	%rbx
	ret
	.size	popcount, .-popcount

	.section	.rodata.cst32,"aM",@progbits,32
	.p2align	5
.LC0:						# popcount(nibble), duplicated per lane
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.LC1:
	.fill	32, 1, 15			# 0x0f in every byte

	.section	.note.GNU-stack,"",@progbits
