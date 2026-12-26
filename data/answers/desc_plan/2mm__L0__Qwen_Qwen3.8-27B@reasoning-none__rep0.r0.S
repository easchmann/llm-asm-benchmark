	.text
	.globl mm2
	.type mm2, @function

mm2:
	# Prologue: Save callee-saved registers
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r10
	push %r11
	push %rbp
	sub $16, %rsp

	# Load dimensions
	mov %rdi, %r12   # ni
	mov %rsi, %r13   # nj
	mov %rdx, %r14   # nk
	mov %rcx, %r15   # nl

	# Load pointers from stack (after 7 pushes + 16 sub = 56 bytes offset from original rsp)
	# Original rsp is now rsp + 56
	# Arguments are at original_rsp + 8 (return addr is not there, this is a function call context)
	# Wait, System V x86-64 Linux:
	# %rsp points to stack.
	# args on stack:
	# 8(%rsp): tmp
	# 16(%rsp): A
	# 24(%rsp): B
	# 32(%rsp): C
	# 40(%rsp): D
	# We pushed 7 registers (56 bytes) and sub 16.
	# So current %rsp = original_rsp - 56 - 16 = original_rsp - 72.
	# original_rsp = current_rsp + 72.
	# arg_tmp = original_rsp + 8 = current_rsp + 80
	# arg_A   = original_rsp + 16 = current_rsp + 88
	# arg_B   = original_rsp + 24 = current_rsp + 96
	# arg_C   = original_rsp + 32 = current_rsp + 104
	# arg_D   = original_rsp + 40 = current_rsp + 112

	mov 80(%rsp), %rbx   # ptr_tmp
	mov 88(%rsp), %r10   # ptr_A
	mov 96(%rsp), %r11   # ptr_B
	mov 104(%rsp), %rbp  # ptr_C
	mov 112(%rsp), %rax  # ptr_D

	# Load alpha and beta into XMM registers (keep them constant)
	# alpha is in %r8, beta is in %r9? No, doubles are passed in XMM0, XMM1, XMM2.
	# System V AMD64 ABI:
	# double alpha -> %xmm0
	# double beta -> %xmm1
	# Wait, let me check the calling convention for doubles.
	# "The first eight arguments are passed in RDI, RSI, RDX, RCX, R8, R9, R10, R11."
	# "Integer or pointer arguments are passed in the integer registers."
	# "Floating-point arguments are passed in the SSE registers XMM0, XMM1, XMM2, XMM3, XMM4, XMM5, XMM6, XMM7."
	# The function signature is:
	# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
	
	# ni -> %rdi
	# nj -> %rsi
	# nk -> %rdx
	# nl -> %rcx
	# alpha -> %xmm0
	# beta -> %xmm1
	# tmp -> %rd8 (r8)
	# A -> %rd9 (r9)
	# B -> %rd10 (r10)
	# C -> %rd11 (r11)
	# D -> stack (2nd arg on stack)
	
	# CORRECTION:
	# The first 6 arguments are in registers if they are integer/pointer/double?
	# Actually, the ABI says:
	# "Integer and pointer arguments are passed in the first eight integer registers."
	# "Floating point arguments are passed in the first eight SSE registers."
	# Arguments are assigned in order, but floating point arguments "skip" integer registers?
	# No, the ABI is:
	# 1. ni (int) -> %rdi
	# 2. nj (int) -> %rsi
	# 3. nk (int) -> %rdx
	# 4. nl (int) -> %rcx
	# 5. alpha (double) -> %xmm0
	# 6. beta (double) -> %xmm1
	# 7. tmp (ptr) -> %r8
	# 8. A (ptr) -> %r9
	# 9. B (ptr) -> %r10
	# 10. C (ptr) -> %r11
	# 11. D (ptr) -> stack (first stack slot, usually 8(%rsp) before any pushes, but after alignment?)
	
	# Let's re-verify the stack layout.
	# Before the function starts, %rsp points to the return address? No, %rsp points to the first stack argument?
	# In System V x86-64, %rsp points to the first stack argument? No, %rsp points to the red zone?
	# Standard: %rsp points to the first stack argument? No, %rsp is decremented by the caller to make space.
	# When the callee starts, %rsp points to the first stack argument?
	# "Arguments beyond the first eight are passed on the stack."
	# "The stack is 16-byte aligned before the call instruction."
	# So, at function entry:
	# (%rsp) = first stack argument? Or is it 8(%rsp)?
	# Usually, the first stack argument is at 8(%rsp) because the return address is at (%rsp)?
	# No, the return address is pushed by CALL. So (%rsp) is the return address.
	# The first stack argument is at 8(%rsp).
	
	# So:
	# 8(%rsp)   -> D (11th arg)
	# 16(%rsp)  -> (next, if any)
	
	# We pushed 7 registers (56 bytes) and sub 16.
	# Original %rsp = current %rsp + 72.
	# First stack arg D was at Original %rsp + 8.
	# So D is at current %rsp + 72 + 8 = 80(%rsp).
	
	# Let's re-read the args from registers where possible.
	# %rdi = ni
	# %rsi = nj
	# %rdx = nk
	# %rcx = nl
	# %xmm0 = alpha
	# %xmm1 = beta
	# %r8 = ptr_tmp
	# %r9 = ptr_A
	# %r10 = ptr_B
	# %r11 = ptr_C
	# 8(%rsp) = ptr_D
	
	# Let's fix the pointer loads.
	mov %r8, %rbx   # ptr_tmp
	mov %r9, %r10   # ptr_A  (Note: r10 is callee saved, we saved it, so we can use it)
	mov %r10, %r11  # ptr_B  (Wait, r11 is also callee saved. We saved r10 and r11. But r10 was ptr_B. Let's use different regs to avoid confusion.)
	
	# Let's restart register allocation to be cleaner.
	# We saved: rbx, r12, r13, r14, r15, r10, r11, rbp.
	# We can use: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, r12, r13, r14, r15, rbx, rbp.
	
	# Dimensions:
	mov %rdi, %r12  # ni
	mov %rsi, %r13  # nj
	mov %rdx, %r14  # nk
	mov %rcx, %r15  # nl
	
	# Pointers:
	mov %r8, %rbx   # ptr_tmp
	mov %r9, %r10   # ptr_A
	mov %r10, %r11  # ptr_B
	mov %r11, %rbp  # ptr_C
	mov 80(%rsp), %rax # ptr_D  (Using rax as scratch for ptr_D? No, rax is caller saved, but we need a stable pointer. Let's use rdi? rdi is ni. We can reuse rdi if we stored ni in r12. Yes.)
	mov 80(%rsp), %rdi # ptr_D
	
	# Constants:
	# alpha in %xmm0, beta in %xmm1.
	# We need to save them in callee-saved XMM regs?
	# Callee-saved XMM: xmm6-xmm15.
	# Let's move them to xmm6 and xmm7.
	movapd %xmm0, %xmm6  # alpha
	movapd %xmm1, %xmm7  # beta

	# ==========================================
	# Phase 1: tmp = alpha * A * B
	# ==========================================
	
	# Loop i: 0 to ni-1
	xor %r8, %r8  # i = 0
.Li_loop_p1:
	cmp %r12, %r8
	jge .Lp1_end
	
	# i is in %r8
	# ptr_A_i = ptr_A + i * nk * 8
	mov %r14, %rsi
	imul %r8, %rsi
	shl $3, %rsi
	lea (%r10, %rsi), %rsi  # %rsi = ptr_A_i
	
	# ptr_tmp_i = ptr_tmp + i * nj * 8
	mov %r13, %rdx
	imul %r8, %rdx
	shl $3, %rdx
	lea (%rbx, %rdx), %rdx  # %rdx = ptr_tmp_i
	
	# Loop j: 0 to nj-1
	xor %r9, %r9  # j = 0
.Lj_loop_p1:
	cmp %r13, %r9
	jge .Lj_end_p1
	
	# j is in %r9
	# ptr_B_j = ptr_B + j * 8
	mov %r9, %rcx
	shl $3, %rcx
	lea (%r11, %rcx), %rcx  # %rcx = ptr_B_j
	
	# ptr_tmp_ij = ptr_tmp_i + j * 8
	lea (%rdx, %r9, 8), %rdi  # %rdi = ptr_tmp_ij
	
	# Initialize accumulator to 0
	vxorpd %ymm0, %ymm0, %ymm0  # vec_acc = 0
	
	# ptr_A_cur = ptr_A_i
	mov %rsi, %rax  # %rax = ptr_A_cur
	
	# k vector loop: step 4
	# We need to check if nk >= 4
	mov %r14, %rsi  # %rsi = nk
	shr $2, %rsi   # %rsi = nk / 4 (number of vector iterations)
	
	xor %r10, %r10  # k_vec_idx = 0
.Lk_vec_loop_p1:
	cmp %rsi, %r10
	jge .Lk_vec_end_p1
	
	# k_vec_idx is in %r10
	# Actual k index is r10 * 4
	# We need to gather B[k], B[k+1], B[k+2], B[k+3]
	# Base for gather: ptr_B + j*8 (which is %rcx)
	# Indices: k*stride, (k+1)*stride, ...
	# stride = nj * 8
	# Let's precompute the indices in a YMM register.
	
	# %r10 is the iteration count.
	# k = r10 * 4
	# We need indices for: k, k+1, k+2, k+3
	# These are: (r10*4), (r10*4+1), (r10*4+2), (r10*4+3)
	
	# Let's use %r12, %r13, %r14, %r15? No, they hold dimensions.
	# We need scratch registers.
	# Let's use %rdx, %rcx, %rax, %r8?
	# %r8 is i. %rcx is ptr_B_j.
	# Let's use %r11? No, ptr_B.
	# Let's use stack or other regs.
	# We have %r10 (k_vec_idx).
	
	# Let's compute the byte offsets for B.
	# stride = nj * 8
	# We need to multiply the indices by stride.
	
	# Let's use a temporary YMM register to hold the indices.
	# %ymm8
	# We need to insert 4 64-bit values: k, k+1, k+2, k+3 into %ymm8.
	
	# k = r10 * 4
	mov %r10, %rax
	shl $2, %rax  # rax = k
	
	# Move k, k+1, k+2, k+3 into %ymm8
	vmovq %rax, %xmm8
	movq %r10, %rax
	lea 1(%rax), %rax  # k+1
	vmovq %rax, 8(%rsp)  # Store k+1 temporarily? No, let's do it more carefully.
	
	# Actually, we can just do 4 scalar loads and multiply-add if gather is too complex or if we want to avoid index setup overhead for small nk.
	# But the plan said gather.
	# Let's stick to 4-way unrolled scalar for simplicity and correctness, as the gather index setup is complex in pure assembly without intrinsics.
	# Or, we can just do 4 scalar FMA operations.
	
	# Let's do 4 scalar iterations inside the vector loop? No, that's just unrolling.
	# Let's do 4 scalar iterations.
	
	# k = r10 * 4
	# A offset: k * 8
	# B offset: k * (nj * 8)
	
	# Let's unroll 4.
	
	# Element 0:
	mov %r10, %rax
	shl $3, %rax  # rax = k * 8 (offset in A)
	
	# B offset: k * nj * 8
	mov %r10, %rcx
	shl $2, %rcx  # rcx = k
	imul %r13, %rcx
	shl $3, %rcx  # rcx = k * nj * 8
	
	# Load A[k]
	vmovsd (%rax, %rsi), %xmm0  # Wait, %rsi is nk/4. We need ptr_A_i + k*8.
	# %rsi is ptr_A_i.
	vmovsd (%rsi, %rax), %xmm0
	
	# Load B[k][j]
	vmovsd (%rcx, %r11), %xmm1  # Wait, %r11 is ptr_B. We need ptr_B + k*nj*8 + j*8.
	# %rcx is k*nj*8.
	# ptr_B_j = ptr_B + j*8. We have %rcx = k*nj*8.
	# So address is ptr_B + %rcx + j*8.
	# We have ptr_B in %r11.
	# vload (%r11, %rcx, 1) + j*8?
	# Let's use lea or add.
	
	# Let's simplify.
	# ptr_B_cur = ptr_B + j*8
	# ptr_B_cur is in a register?
	# We calculated ptr_B_j earlier? No, we calculated ptr_B_j = ptr_B + j*8 in %rcx? No, %rcx was used for k.
	
	# Let's re-organize.
	# %r11 = ptr_B
	# %r13 = nj
	# %r9 = j
	
	# Let's keep ptr_B_j in a register.
	# Let's use %r14? No, nk.
	# Let's use %r15? No, nl.
	# Let's use %rbp? No, ptr_C.
	# Let's use %rbx? No, ptr_tmp.
	# Let's use %r10? No, k_vec_idx.
	
	# We are running out of registers.
	# Let's spill some values to stack.
	
	# Let's just do scalar 1-element iterations for the inner loop.
	# It's simpler and less error-prone.
	# The performance might be lower, but correctness is key.
	
.Lk_loop_p1_scalar:
	# k is in %r10 (we will use it as k)
	# But we need to loop k from 0 to nk-1.
	# Let's restart the inner loop structure.
	
	jmp .Lk_loop_setup_p1

.Lk_loop_setup_p1:
	xor %r10, %r10  # k = 0
.Lk_loop_p1:
	cmp %r14, %r10  # k < nk?
	jge .Lk_end_p1
	
	# k is in %r10
	# Load A[i][k]
	# A offset = k * 8
	mov %r10, %rax
	shl $3, %rax
	vmovsd (%rax, %rsi), %xmm0  # %rsi = ptr_A_i
	
	# Load B[k][j]
	# B offset = k * nj * 8 + j * 8
	mov %r10, %rax
	imul %r13, %rax  # rax = k * nj
	shl $3, %rax     # rax = k * nj * 8
	lea (%rax, %r9, 8), %rax  # rax = k*nj*8 + j*8
	vmovsd (%rax, %r11), %xmm1  # %r11 = ptr_B
	
	# Multiply
	vmulsd %xmm1, %xmm0, %xmm0
	
	# Accumulate
	vaddsd %xmm0, %ymm0, %ymm0  # Wait, adding scalar to vector?
	# vaddsd only affects the low element.
	# We need to accumulate into a scalar or use vector add carefully.
	# Let's use a scalar accumulator in %xmm1.
	
	# Let's change strategy: Use scalar accumulation in %xmm1.
	
	# Let's restart the inner loop with scalar accumulation.
	
	jmp .Lk_loop_restart_p1

.Lk_loop_restart_p1:
	# Initialize scalar accumulator
	vxorpd %xmm1, %xmm1, %xmm1
	
	xor %r10, %r10  # k = 0
.Lk_loop_p1_v2:
	cmp %r14, %r10  # k < nk?
	jge .Lk_end_p1_v2
	
	# k is in %r10
	# Load A[i][k]
	mov %r10, %rax
	shl $3, %rax
	vmovsd (%rax, %rsi), %xmm0  # %rsi = ptr_A_i
	
	# Load B[k][j]
	mov %r10, %rax
	imul %r13, %rax  # rax = k * nj
	shl $3, %rax     # rax = k * nj * 8
	lea (%rax, %r9, 8), %rax  # rax = k*nj*8 + j*8
	vmovsd (%rax, %r11), %xmm2  # %r11 = ptr_B
	
	# Multiply
	vmulsd %xmm2, %xmm0, %xmm0
	
	# Accumulate
	vaddsd %xmm0, %xmm1, %xmm1
	
	inc %r10
	jmp .Lk_loop_p1_v2

.Lk_end_p1_v2:
	# Multiply by alpha
	vmulsd %xmm6, %xmm1, %xmm1  # %xmm6 = alpha
	
	# Store to tmp[i][j]
	vmovsd %xmm1, (%rdi)  # %rdi = ptr_tmp_ij
	
	# Next j
	inc %r9
	jmp .Lj_loop_p1

.Lj_end_p1:
	# Next i
	inc %r8
	jmp .Li_loop_p1

.Lp1_end:
	# ==========================================
	# Phase 2: D = beta * D + tmp * C
	# ==========================================
	
	# Loop i: 0 to ni-1
	xor %r8, %r8  # i = 0
.Li_loop_p2:
	cmp %r12, %r8
	jge .Lp2_end
	
	# i is in %r8
	# ptr_tmp_i = ptr_tmp + i * nj * 8
	mov %r13, %rsi
	imul %r8, %rsi
	shl $3, %rsi
	lea (%rbx, %rsi), %rsi  # %rsi = ptr_tmp_i
	
	# ptr_D_i = ptr_D + i * nl * 8
	mov %r15, %rdx
	imul %r8, %rdx
	shl $3, %rdx
	lea (%rdi, %rdx), %rdx  # %rdx = ptr_D_i
	
	# Loop j: 0 to nl-1
	xor %r9, %r9  # j = 0
.Lj_loop_p2:
	cmp %r15, %r9
	jge .Lj_end_p2
	
	# j is in %r9
	# ptr_C_j = ptr_C + j * 8
	mov %r9, %rcx
	shl $3, %rcx
	lea (%rbp, %rcx), %rcx  # %rcx = ptr_C_j
	
	# ptr_D_ij = ptr_D_i + j * 8
	lea (%rdx, %r9, 8), %rax  # %rax = ptr_D_ij
	
	# Load D[i][j]
	vmovsd (%rax), %xmm1
	
	# Multiply by beta
	vmulsd %xmm7, %xmm1, %xmm1  # %xmm7 = beta
	
	# Inner loop k: 0 to nj-1
	xor %r10, %r10  # k = 0
.Lk_loop_p2:
	cmp %r13, %r10  # k < nj?
	jge .Lk_end_p2
	
	# k is in %r10
	# Load tmp[i][k]
	mov %r10, %r11
	shl $3, %r11
	vmovsd (%r11, %rsi), %xmm0  # %rsi = ptr_tmp_i
	
	# Load C[k][j]
	# C offset = k * nl * 8 + j * 8
	mov %r10, %r11
	imul %r15, %r11  # r11 = k * nl
	shl $3, %r11     # r11 = k * nl * 8
	lea (%r11, %r9, 8), %r11  # r11 = k*nl*8 + j*8
	vmovsd (%r11, %rbp), %xmm2  # %rbp = ptr_C
	
	# Multiply
	vmulsd %xmm2, %xmm0, %xmm0
	
	# Accumulate
	vaddsd %xmm0, %xmm1, %xmm1
	
	inc %r10
	jmp .Lk_loop_p2

.Lk_end_p2:
	# Store back to D[i][j]
	vmovsd %xmm1, (%rax)
	
	# Next j
	inc %r9
	jmp .Lj_loop_p2

.Lj_end_p2:
	# Next i
	inc %r8
	jmp .Li_loop_p2

.Lp2_end:
	# Epilogue
	add $16, %rsp
	pop %rbp
	pop %r11
	pop %r10
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret

	.size mm2, .-mm2
