# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Phase 1: tmp[i] = dot(A row i, x)
# Phase 2: y += tmp[i] * A row i  (y zeroed first, its contents are undefined)
#
# Bug fixed from previous version: the scalar-tail dot-product accumulation
# used vaddsd with %ymm0 as destination. VEX-encoded 128-bit instructions
# ZERO the upper 128 bits of the destination, which destroyed partial sums
# p2/p3 held in lanes 2/3 of the ymm accumulator. The tail accumulation now
# uses a separate register (%xmm4) that is added in after the horizontal
# reduction.
#
# Uses AVX with scalar (SD) tails for n % 4.

	.text
	.globl atax
atax:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15

	# SysV args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	mov  %rdx, %rbx                 # rbx = A
	mov  %rcx, %r12                 # r12 = x
	mov  %r8,  %r13                 # r13 = y
	mov  %r9,  %r14                 # r14 = tmp (advances one double per row)

	mov  %rsi, %r15
	shr  $2, %r15                   # r15 = n / 4  (number of 4-double blocks)
	mov  %rsi, %rbp
	and  $3, %rbp                   # rbp = n % 4  (scalar tail length)
	mov  %rsi, %r11
	shl  $3, %r11                   # r11 = n * 8  (row stride in bytes)

	# rdi holds m: used directly as the row countdown counter.
	# r10 = current row pointer (starts at A).
	mov  %rbx, %r10

	# ---------------- zero y[0 .. n) ----------------
	vxorpd %ymm1, %ymm1, %ymm1
	mov  %r13, %r8
	mov  %r15, %rax
	test %rax, %rax
	jz   .Lzero_tail
.Lzero_vec:
	vmovupd %ymm1, (%r8)
	add  $32, %r8
	dec  %rax
	jnz  .Lzero_vec
.Lzero_tail:
	mov  %rbp, %rax
	test %rax, %rax
	jz   .Lzero_done
.Lzero_tail_loop:
	vmovsd %xmm1, (%r8)
	add  $8, %r8
	dec  %rax
	jnz  .Lzero_tail_loop
.Lzero_done:

	# ---------------- row loop ----------------
.Lrow:
	# --- tmp[i] = dot(row, x) ---
	vxorpd %ymm0, %ymm0, %ymm0      # ymm0 = vector accumulator (4 partial sums)
	xor  %eax, %eax                 # xmm4 = scalar tail accumulator
	mov  %r12, %rdx                 # rdx = x
	mov  %r10, %rcx                 # rcx = row
	mov  %r15, %r9
	test %r9, %r9
	jz   .Ldot_tail
.Ldot_vec:
	vmovupd (%rdx), %ymm1
	vmovupd (%rcx), %ymm2
	vmulpd %ymm2, %ymm1, %ymm1
	vaddpd %ymm1, %ymm0, %ymm0
	add  $32, %rdx
	add  $32, %rcx
	dec  %r9
	jnz  .Ldot_vec
.Ldot_tail:
	mov  %rbp, %r9
	test %r9, %r9
	jz   .Ldot_hadd
.Ldot_tail_loop:
	vmovsd (%rdx), %xmm1
	vmovsd (%rcx), %xmm2
	vmulsd %xmm2, %xmm1, %xmm1
	vaddsd %xmm1, %xmm4, %xmm4      # accumulate tail in separate register
	add  $8, %rdx
	add  $8, %rcx
	dec  %r9
	jnz  .Ldot_tail_loop
.Ldot_hadd:
	# horizontal sum: ymm0 = [p0, p1, p2, p3]
	vextractf128 $1, %ymm0, %xmm1   # xmm1 = [p2, p3]
	vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [p0+p2, p1+p3] (upper ymm zeroed, ok)
	vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = (p1+p3) + (p0+p2) = vector total
	vaddsd %xmm4, %xmm0, %xmm0      # add scalar-tail total
	vmovsd %xmm0, (%r14)            # tmp[i] = dot product
	vbroadcastsd %xmm0, %ymm3       # ymm3 = tmp[i] in all lanes (AVX2)

	# --- y += tmp[i] * row ---
	mov  %r10, %rdx                 # rdx = row
	mov  %r13, %r8                  # r8  = y
	mov  %r15, %r9
	test %r9, %r9
	jz   .Laxpy_tail
.Laxpy_vec:
	vmovupd (%rdx), %ymm1
	vmovupd (%r8), %ymm2
	vmulpd %ymm3, %ymm1, %ymm1
	vaddpd %ymm1, %ymm2, %ymm2
	vmovupd %ymm2, (%r8)
	add  $32, %rdx
	add  $32, %r8
	dec  %r9
	jnz  .Laxpy_vec
.Laxpy_tail:
	mov  %rbp, %r9
	test %r9, %r9
	jz   .Lrow_end
.Laxpy_tail_loop:
	vmovsd (%rdx), %xmm1
	vmulsd %xmm3, %xmm1, %xmm1
	vmovsd (%r8), %xmm2
	vaddsd %xmm1, %xmm2, %xmm2
	vmovsd %xmm2, (%r8)
	add  $8, %rdx
	add  $8, %r8
	dec  %r9
	jnz  .Laxpy_tail_loop
.Lrow_end:
	add  %r11, %r10                 # advance to next row of A
	add  $8, %r14                   # advance tmp pointer
	dec  %rdi                       # row countdown
	jnz  .Lrow

	pop  %r15
	pop  %r14
	pop  %r13
	pop  %r12
	pop  %rbp
	pop  %rbx
	ret
