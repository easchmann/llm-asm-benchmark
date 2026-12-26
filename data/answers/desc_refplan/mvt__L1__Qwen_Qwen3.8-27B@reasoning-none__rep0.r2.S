	.file	"mvt.S"
	.text
	.globl mvt
	.type mvt, @function
mvt:
	# System V: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
	# Only caller-saved registers used: rax, rcx, rdx, rsi, rdi, r10-r15

	mov	%rdi, %r10		# r10 = n (save)
	mov	%rsi, %r11		# r11 = x1
	mov	%rdx, %r12		# r12 = x2
	mov	%rcx, %r13		# r13 = y_1
	mov	%r8, %r14		# r14 = y_2
	mov	%r9, %r15		# r15 = A

	# rax = n & -4
	mov	%r10, %rax
	and	$-4, %rax
	mov	%rax, %rcx		# rcx = n_aligned

	# r8 = row pointer into A (starts at A)
	mov	%r15, %r8

	# r9 = i (row index)
	mov	$0, %r9

	# Check if n >= 1
	test	%r10, %r10
	je	.Ldone

.Lrow_loop:
	# r9 = i, r8 = current row pointer (A + i*n*8)
	# r10 = n, r11 = x1, r12 = x2, r13 = y_1, r14 = y_2, rcx = n_aligned

	# Load y_2[i] and broadcast to ymm0
	mov	%r9, %rax
	shl	$3, %rax
	add	%r14, %rax
	movsd	(%rax), %xmm0
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = y_2[i]

	# Initialize dot product accumulator
	vpxor	%ymm1, %ymm1, %ymm1	# ymm1 = 0 (dot product accumulator)

	# j = 0
	mov	$0, %r11		# r11 = j

	# Vector loop: j from 0 to n_aligned-1, step 4
.Lvec_test:
	cmp	%rcx, %r11		# j < n_aligned?
	je	.Lvec_done

	# r8 = row_ptr, r11 = j
	# Load A[i][j..j+3] from r8 + r11*8
	# r13 = y_1, load y_1[j..j+3] from r13 + r11*8
	# ymm2 = A row segment, ymm3 = y_1 segment
	# ymm1 += ymm2 * ymm3

	mov	%r11, %rax
	shl	$3, %rax

	# Load A[i][j..j+3]
	vmovupd	(%r8,%rax), %ymm2

	# Load y_1[j..j+3]
	vmovupd	(%r13,%rax), %ymm3

	# ymm1 += A * y_1
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1

	# x2[j..j+3] += A[i][j..j+3] * y_2[i]
	# ymm4 = A * y_2[i]
	vmulpd	%ymm0, %ymm2, %ymm4

	# Load x2[j..j+3], add ymm4, store back
	vmovupd	(%r12,%rax), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%r12,%rax)

	# j += 4
	add	$4, %r11
	jmp	.Lvec_test

.Lvec_done:
	# Reduce ymm1 to scalar
	# ymm1 has 4 doubles in lanes 0-3
	# Use vextractf128 or shuffle to get lane 1, then add
	vextractf128	$1, %ymm1, %xmm2
	vunpcklpd	%xmm2, %xmm1, %xmm1	# xmm1 = [lane0, lane2]
	vshufpd	$5, %xmm1, %xmm1, %xmm1	# xmm1 = [lane0, lane0+lane2]
	vaddpd	%xmm1, %xmm1, %xmm1		# xmm1 = lane0+lane2 (scalar dot)

	# Now handle tail: j from n_aligned to n-1
.Ltail:
	cmp	%r10, %r11		# j < n?
	je	.Ltail_done

	mov	%r11, %rax
	shl	$3, %rax

	# Load A[i][j]
	movsd	(%r8,%rax), %xmm2

	# Load y_1[j]
	movsd	(%r13,%rax), %xmm3

	# dot += A[i][j] * y_1[j]
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1

	# x2[j] += A[i][j] * y_2[i]
	# xmm2 has A[i][j], multiply by y_2[i] (xmm0)
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3	# xmm3 = x2[j] + A[i][j]*y_2[i] (temporary)
	movsd	%xmm3, (%r12,%rax)		# store back to x2[j]

	# j += 1
	add	$1, %r11
	jmp	.Ltail

.Ltail_done:
	# x1[i] += dot product (xmm1)
	mov	%r9, %rax
	shl	$3, %rax
	vaddsd	%xmm1, (%r11,%rax), %xmm0	# xmm0 = x1[i] + dot
	movsd	%xmm0, (%r11,%rax)		# store back to x1[i]

	# Advance to next row: i += 1, r8 += n*8
	add	$1, %r9

	# r8 += n * 8
	mov	%r10, %rax
	shl	$3, %rax
	add	%rax, %r8

	# Check if i < n
	cmp	%r10, %r9
	je	.Ldone
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
