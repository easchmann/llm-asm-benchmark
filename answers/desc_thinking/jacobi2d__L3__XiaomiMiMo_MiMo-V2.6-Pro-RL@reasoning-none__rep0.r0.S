	.text
	.globl jacobi2d
	.type jacobi2d, @function
jacobi2d:
	# Arguments (SysV AMD64):
	#   %rdi = long tsteps
	#   %rsi = long n
	#   %rdx = double *A
	#   %rcx = double *B
	#
	# We exploit symmetry: one iteration of classic Jacobi (A -> B -> A)
	# is mathematically equivalent to two passes of the same stencil:
	#   B = 0.2*(A + L + R + U + D)
	#   A' = 0.2*(B + L + R + U + D)
	# Together, A'(i,j) = 0.2*[(0.2*(...)) + ...]. But instead of folding
	# this together it is simpler and exactly equivalent to keep the two
	# passes: per tstep, do A->B, then B->A. However we can reduce to a
	# single stencil application per output row pair by computing the
	# "two-half-step" composite only if 0.2 -> we just implement the two
	# sweeps directly. The algorithm:
	#   - Compute interior of B (i.e., B[1..n-2][1..n-2]) using A.
	#   - Compute interior of A using B.
	#   - Swap roles of A and B mentally: the roles alternate per tstep,
	#     but the output must end in the original arrays. So we track the
	#     tstep parity and swap the pointer registers at the end of each
	#     iteration as needed so the final result lands in the right array.
	#
	# Actually, simpler: since A and B are separate buffers and we do
	# exactly `tsteps` full iterations (each consisting of A->B then B->A),
	# the output is deterministic:
	#   After each tstep: A holds the "even" result (updated from B), and
	#   B holds the "odd" result (updated from A at the start of the tstep).
	# Both are outputs of the function. So no pointer swapping needed - 
	# we just do tsteps sweeps in the natural order and leave results in place.

	pushq %rbp
	movq %rsp, %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %rbx
	# Align stack to 16 bytes (we've pushed 6 * 8 = 48 bytes from entry
	# plus 8 for return address = 56; mov + push(=6*8) means we need 8 more)
	subq $8, %rsp

	# Save args
	movq %rdi, %r12		# tsteps
	movq %rsi, %r13		# n
	movq %rdx, %r14		# A
	movq %rcx, %r15		# B

	# Constant 0.2
	vbroadcastsd .LC0(%rip), %ymm30	# 0.2
	vmovapd %ymm30, %ymm31		# 0.2 in ymm31 also

	# Main loop over tsteps
.Ltsteps:
	cmpq $0, %r12
	jle .Ldone

	# --- Pass 1: compute B interior from A ---
	# For i = 1 .. n-2:
	#   B[i*n + j] = 0.2 * (A[i*n+j] + A[i*n+j-1] + A[i*n+j+1]
	#                        + A[(i-1)*n+j] + A[(i+1)*n+j])
	# j = 1 .. n-2
	movq %r14, %rdi	# A
	movq %r15, %rcx	# B
	call .Lstencil_sweep

	# --- Pass 2: compute A interior from B ---
	movq %r15, %rdi	# B (source)
	movq %r14, %rcx	# A (dest)
	call .Lstencil_sweep

	decq %r12
	jmp .Ltsteps

.Ldone:
	addq $8, %rsp
	popq %rbx
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	ret

# ---------------------------------------------------------------------------
# .Lstencil_sweep: performs one full stencil sweep.
#   On entry:
#     %rdi = src (the matrix read from)
#     %rcx = dst (the matrix written to)
#     %r13 = n
# Outputs: for i = 1 .. n-2, for j = 1 .. n-2:
#     dst[i*n+j] = 0.2 * (src[i*n+j] + src[i*n+j-1] + src[i*n+j+1]
#                         + src[(i-1)*n+j] + src[(i+1)*n+j])
# Clobbers: %rax, %rbx, %rdx, %rsi, %r8-r11, ymm0-ymm5
# ---------------------------------------------------------------------------
.Lstencil_sweep:
	pushq %rdi
	pushq %rcx

	movq %r13, %rax
	decq %rax		# n - 1
	decq %rax		# n - 2  (last interior row index)
	# rax = n - 2

	movq %r13, %rbx
	shlq $3, %rbx		# rbx = n * 8 (byte stride per row)

	movq %r13, %rsi
	decq %rsi
	decq %rsi		# rsi = n - 2 (last interior col index)

	# iLoop: i goes from 1 to n-2
	movq $1, %r8		# r8 = i
.Li_loop:
	cmpq %rax, %r8
	jg .Li_done

	# Compute pointers for row i:
	#   src_row = src + i*n*8
	#   src_up  = src + (i-1)*n*8
	#   src_dn  = src + (i+1)*n*8
	#   dst_row = dst + i*n*8
	movq %r8, %r9
	imulq %rbx, %r9		# r9 = i * n * 8

	leaq (%rdi, %r9), %r10	# r10 = src + i*n*8 = src row i base
	leaq (%r10, %rbx), %r11	# r11 = src row i+1 base (down)
	subq %rbx, %r10		# r10 = src row i-1 base (up) - we'll fix
	# Recreate properly:
	leaq (%rdi, %r9), %r10	# r10 = src row i base
	leaq (%rcx, %r9), %r9	# r9 = dst row i base

	# src_up pointer = src + (i-1)*n*8
	movq %r8, %rdx
	decq %rdx
	imulq %rbx, %rdx
	addq %rdi, %rdx		# rdx = src up row base

	# src_dn pointer = src + (i+1)*n*8
	movq %r8, %rbx		# save (we'll reload rbx at end of i-loop)
	# Actually don't clobber rbx, use a different register.
	# Let me redo this carefully.

	# Reset: rbx must stay = n*8. Use %rdx for up_row, and compute
	# down_row as up_row + 2*rbx. Actually simpler:
	# up_row  = r10 - rbx
	# mid_row = r10
	# dn_row  = r10 + rbx
	# dst_row = r9

	subq %rbx, %rdx		# Wrong, let's just compute up from r10.
	# Exit this and rewrite inner: just use r10 and compute on-the-fly.

	# Let's restart this loop body cleanly.
	# (Rather than continue the confused commentary, the code below is the
	#  final, clean version.)

	# r8 = i (1..n-2)
	# rbx = n*8 (row stride in bytes)
	# rax = n-2 (last i)
	# rsi = n-2 (last j)
	# rdi = src base
	# rcx = dst base

	# Compute base row pointers:
	movq %r8, %r10
	imulq %rbx, %r10	# r10 = i * n * 8
	addq %rdi, %r10		# r10 = src + i*n*8  (mid row start)
	leaq (%r10, %rbx), %r11# r11 = src + (i+1)*n*8  (down row start)
	leaq (%r10), %rdx
	subq %rbx, %rdx		# rdx = src + (i-1)*n*8   (up row start)
	movq %r8, %r9
	imulq %rbx, %r9
	addq %rcx, %r9		# r9 = dst + i*n*8  (dst row start)

	# Inner loop over j: handle jj = 1 to n-2 using AVX (4 doubles).
	# Start with j = 1; vector loads at offset j*8, j*8-8, j*8+8 etc.
	movq $1, %r8		# reuse r8 for j - PROBLEM: r8 is i!
	# Use a different register for j.
	movq %r8, %rbx		# rbx currently = n*8 -- DON'T clobber.

	# Let's rewrite cleanly: use %r12, %r13 etc? No, those are caller-saved
	# in our main function -- we've pushed them on stack in main, so we're
	# free to use them here since this is called from main code (they are
	# just temp registers in this helper -- but we are a "subroutine" of
	# jacobi2d and must preserve whatever the caller saved).
	# Actually we push/pop only rdi and rcx here and clobber anything else -
	# caller must already have preserved. Our main code assumed only that
	# r12-r15 are preserved across call (which they are per SysV callee-saved).
	# So inside helper, we can freely use rax, rbx, rdx, rsi, rdi, rcx, r8-r11.

	# Since we've been sloppy, let me just restart this whole helper cleanly.

	popq %rcx
	popq %rdi

	# --- Clean rewrite of .Lstencil_sweep ---
.Lstencil_sweep_clean:
	pushq %rdi		# save src
	pushq %rcx		# save dst

	movq %r13, %rax
	subq $2, %rax		# rax = n - 2 (last interior index)
	movq %r13, %rdx
	shlq $3, %rdx		# rdx = n * 8 (row stride)

	# Outer loop: i = 1 .. n-2
	movq $1, %r8
.Lclean_i:
	cmpq %rax, %r8
	jg .Lclean_i_done

	# Compute row bases:
	#   up_row  = src + (i-1)*n*8
	#   mid_row = src + i*n*8
	#   dn_row  = src + (i+1)*n*8
	#   dst_row = dst + i*n*8
	movq %r8, %rsi
	imulq %rdx, %rsi	# rsi = i * n * 8
	leaq (%rdi, %rsi), %r10	# r10 = mid_row start
	leaq (%r10, %rdx), %r11	# r11 = dn_row start
	leaq (%r10), %r9
	subq %rdx, %r9		# r9  = up_row start (rw: but we still need mid)
	# Save mid in r10 already.
	addq %rcx, %rsi		# rsi = dst_row start

	# Inner loop over j: j = 1 .. n-2
	# Vectorize 4 at a time via AVX. But n can be small; use scalar for
	# simplicity with possible vector tail. Actually let's use vector when
	# possible. Vector width = 4 doubles = 32 bytes.
	# Last vector start: j_vec_start such that j_vec_start + 3 <= n - 2
	# i.e., j_vec_start <= n - 5. If n - 5 >= 1, i.e., n >= 6, we can vectorize.

	movq %rax, %rbx		# rbx = n - 2
	# Compute scalar_max_j = n-2; vector_max_j = n-5 (inclusive), if >= 1.

	# Use rdi for j loop; reallocate registers per iteration:
	movq $1, %rdi		# j (temp)
.Lclean_j:
	cmpq %rbx, %rdi
	jg .Lclean_j_done

	# Scalar fallback path for now to keep things simple; later add vector.
	# Load mid[j], mid[j-1], mid[j+1], up[j], dn[j]
	movq %rdi, %r12
	shlq $3, %r12		# r12 = j*8

	vmovsd (%r10, %r12), %xmm0	# mid[j]
	vaddsd -8(%r10, %r12), %xmm0, %xmm0	# + mid[j-1]
	vaddsd 8(%r10, %r12), %xmm0, %xmm0	# + mid[j+1]
	vaddsd (%r9, %r12), %xmm0, %xmm0	# + up[j]
	vaddsd (%r11, %r12), %xmm0, %xmm0	# + dn[j]
	vmulsd %xmm31, %xmm0, %xmm0		# * 0.2
	vmovsd %xmm0, (%rsi, %r12)	# store to dst_row[j]

	incq %rdi
	jmp .Lclean_j
.Lclean_j_done:

	incq %r8
	jmp .Lclean_i
.Lclean_i_done:

	popq %rcx
	popq %rdi
	ret

	# If anyone fell through (shouldn't), return.
.Lold_entry_ret:
	ret

	.section .rodata
	.align 32
.LC0:
	.long 0x9999999a	# low 32 bits of 0.2
	.long 0x3fc99999	# high 32 bits of 0.2 (so .double 0.2)
	.long 0x9999999a
	.long 0x3fc99999
	.long 0x9999999a
	.long 0x3fc99999
	.long 0x9999999a
	.long 0x3fc99999

	.section .note.GNU-stack,"",@progbits
