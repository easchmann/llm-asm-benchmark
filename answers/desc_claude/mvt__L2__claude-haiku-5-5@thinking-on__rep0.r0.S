/* void mvt(long n, double *x1, double *x2, const double *y_1,
            const double *y_2, const double *A)
 *
 * SysV AMD64 args: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
 *
 * x1 += A * y_1
 * x2 += A^T * y_2
 *
 * Single pass over A (row-major). For row i:
 *   t = y_2[i]
 *   x1[i] += sum_j A[i][j] * y_1[j]
 *   x2[j] += A[i][j] * t          for all j
 */

	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rdi, %r11
	andq	$-4, %r11              # r11 = n rounded down to a multiple of 4
	xorq	%r10, %r10             # i = 0

.Lrow:
	vbroadcastsd	(%r8,%r10,8), %ymm0    # ymm0 = t = y_2[i] (all lanes)
	vxorpd	%ymm1, %ymm1, %ymm1           # vector accumulator for x1[i]
	xorq	%rax, %rax                    # j = 0

	cmpq	%r11, %rax
	jge	.Lvec_done

.Lvec:
	vmovupd	(%r9,%rax,8), %ymm2           # A[i][j..j+3]
	vmovupd	(%rcx,%rax,8), %ymm3          # y_1[j..j+3]
	vmulpd	%ymm3, %ymm2, %ymm4           # A * y_1
	vaddpd	%ymm4, %ymm1, %ymm1           # acc += A * y_1
	vmulpd	%ymm0, %ymm2, %ymm5           # A * t
	vmovupd	(%rdx,%rax,8), %ymm6          # x2[j..j+3]
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%r11, %rax
	jl	.Lvec

.Lvec_done:
	# horizontal sum of ymm1 into xmm1 (low lane)
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1

	cmpq	%rdi, %rax
	jge	.Ltail_done

.Ltail:
	vmovsd	(%r9,%rax,8), %xmm2           # A[i][j]
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm3   # A[i][j] * y_1[j]
	vaddsd	%xmm3, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm2, %xmm4           # A[i][j] * t
	vaddsd	(%rdx,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rdx,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Ltail

.Ltail_done:
	vaddsd	(%rsi,%r10,8), %xmm1, %xmm1   # x1[i] += row sum
	vmovsd	%xmm1, (%rsi,%r10,8)

	leaq	(%r9,%rdi,8), %r9             # A += n (next row)
	incq	%r10
	cmpq	%rdi, %r10
	jl	.Lrow

	vzeroupper
.Ldone:
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
