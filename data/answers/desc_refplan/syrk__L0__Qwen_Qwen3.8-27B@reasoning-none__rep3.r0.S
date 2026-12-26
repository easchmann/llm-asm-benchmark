# syrk - symmetric rank-k update
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# C is n x n (row-major), A is n x m (row-major)
# Updates lower triangle of C: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k] for j <= i

    .text
    .globl syrk

syrk:
    pushq %rbx
    movq %rdi, %r12       # r12 = n
    movq %rsi, %rbx       # rbx = m (callee-saved, pushed)
    # rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta

    movq %rcx, %r8        # r8 = pointer to row 0 of A

    # Outer loop: for i = 0; i < n; i++
outer_loop:
    cmpq $0, %r12
    jle .done

    movq %r12, %rdx       # rdx = i (starting from 0, but we track separately)
    movq $0, %rdx         # i = 0

    # Actually, let me restructure. r12 = n.
    # i goes from 0 to n-1.
    # Let's use r14 for i counter.

    movq $0, %r14         # r14 = i

outer_i:
    cmpq %r12, %r14
    jge .done

    # For this i, compute C[i][j] for j = 0, 1, ..., i
    # C[i][j] = beta * C[i][j] + alpha * dot(A[i], A[j])

    # r8 should point to row i of A: A + i*m*8
    # r9 points to row i of C: C + i*n*8
    # Let's compute these pointers.

    movq %r14, %rax
    imulq %rbx, %rax      # rax = i * m
    shlq $3, %rax         # rax = i * m * 8
    leaq (,%rcx,1), %r8   # r8 = A + i*m*8

    movq %r14, %rax
    imulq %r12, %rax      # rax = i * n
    shlq $3, %rax         # rax = i * n * 8
    leaq (,%rdx,1), %r9   # r9 = C + i*n*8

    # Inner loop: j = 0 to i
    movq $0, %r11         # r11 = j

inner_j:
    cmpq %r14, %r11
    jg .next_i

    # Compute dot product: d = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # A[i][k] is at r8 + k*8
    # A[j][k] is at A + j*m*8 + k*8
    # We'll use vectorized 4 doubles per iteration.

    movq %rbx, %rax       # rax = m (number of elements)
    andq $-4, %r15        # r15 = m & -4 (multiple of 4)

    # Actually, let me use a different approach.
    # rbx = m. Let's compute m4 = m & ~3.
    movq %rbx, %r15
    andq $-4, %r15        # r15 = m & -4

    movaps $0.0, %ymm2    # Clear ymm2 for accumulation
    # Actually, we need to be careful with clearing. Let's use vmovaps.

    # Vector part: process 4 doubles at a time
    # k goes from 0 to r15-1 in steps of 4
    testq %r15, %r15
    jz .scalar_part

    # r8 points to A[i][0], r10 will point to A[j][0]
    movq %r11, %rax
    imulq %rbx, %rax      # rax = j * m
    shlq $3, %rax         # rax = j * m * 8
    leaq (,%rcx,1), %r10  # r10 = A + j*m*8

    # Vector loop
    movq %r15, %rax       # rax = remaining vector elements (in units of 4)
    shrq $2, %rax         # rax = r15 / 4 iterations

vec_loop:
    testq %rax, %rax
    jz .scalar_part

    vmovupd 0(%r8), %ymm0
    vmovupd 0(%r10), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq $32, %r8         # Advance by 4 doubles = 32 bytes
    addq $32, %r10
    decq %rax
    jmp vec_loop

scalar_part:
    # Reduce ymm2 to a scalar
    # ymm2 has 4 lanes: [lane0, lane1, lane2, lane3]
    # We need sum of all 4.

    # Extract low 128 bits
    vmovlpd %ymm2, %xmm3
    # Extract high 128 bits
    vpunpckhpd %ymm2, %ymm2, %ymm3   # ymm3 low = lane2, ymm3 high = lane3
    # Now ymm3 low 128 = [lane2, lane3], ymm2 was [lane0, lane1, lane2, lane3]
    # Wait, let me think again.

    # ymm2 = [a, b, c, d] where a=lane0, b=lane1, c=lane2, d=lane3
    # vpunpckhpd ymm2, ymm2, ymm3 -> ymm3 = [c, d, c, d]
    # Now add low 128 of ymm2 to low 128 of ymm3
    # Low 128 of ymm2 = [a, b]
    # Low 128 of ymm3 = [c, d]
    # Add them: [a+c, b+d]
    vaddpd %xmm3, %ymm2, %ymm2  # ymm2 low = [a+c, b+d]

    # Now ymm2 low = [a+c, b+d]
    # We need (a+c) + (b+d)
    # Shufpd to get [b+d, a+c]
    vshufpd $0x1, %ymm2, %ymm2, %ymm2  # Hmm, not quite right
    # Let me try a different approach.
    # After vaddpd, ymm2 = [a+c, b+d, x, y] (upper lanes don't matter)
    # We want to add lane0 and lane1 of the low 128 bits.
    # vshufpd $0x1, %ymm2, %ymm2, %ymm2 gives [b+d, a+c, y, x]
    # Then vaddpd %ymm2, %ymm2, %ymm2 gives [a+b+c+d, a+b+c+d, x+y, x+y]
    # But wait, that's not right either. Let me trace through.

    # Actually, let's be more careful.
    # ymm2 initially = [a, b, c, d]
    # vmovlpd ymm2, xmm3: xmm3 = [a, b] (lower 128 of ymm2)
    # vpunpckhpd ymm2, ymm2, ymm3: ymm3 = [c, d, c, d]
    # vaddpd xmm3, ymm2, ymm2: ymm2 = [a+c, b+d, c+c, d+d]
    # Now I want sum = (a+c) + (b+d)
    # Use vshufpd to swap: vshufpd $1, ymm2, ymm2, ymm2
    # This gives [b+d, a+c, d+d, c+c]
    # Then vaddpd ymm2, ymm2, ymm2 gives [a+b+c+d, a+b+c+d, ...]
    # Then take the low element.

    # But actually, I can just do:
    # vaddpd with a shuffle.
    # Let me use a simpler reduction.

    # Actually, let me restart the reduction.
    # ymm2 = [a, b, c, d] (from the vector accumulation)
    # Add c,d to a,b:
    # vmovhlps to get [c, d] into a register, then add.

    # Let me just do scalar additions since we only have 4 values.
    # Extract each lane and add.
    # This is simpler and good enough for correctness.

    # Move ymm2 to a temporary, extract all 4 doubles
    vmovapd %ymm2, %ymm3    # ymm3 = ymm2 copy
    # Lane 0: [0] of ymm3
    # Lane 1: [8] of ymm3
    # Lane 2: [16] of ymm3
    # Lane 3: [24] of ymm3

    # Actually, for simplicity, let's just unroll the scalar tail and do
    # the entire dot product scalar if m is small, or handle the vector
    # reduction properly.

    # Let me use a cleaner reduction:
    # ymm2 = [a, b, c, d]
    # vaddpd with permute:
    # [a, b] + [c, d] = [a+c, b+d]
    # (a+c) + (b+d) = a+b+c+d

    # First, get [c, d]:
    # vpextrq or vmovhps... In AVX, we can use:
    # vextractf128 $1, %ymm2, %xmm3  # xmm3 = [c, d]
    # vaddpd %xmm3, %ymm2, %ymm2     # ymm2 = [a+c, b+d, ?, ?]
    # Now ymm2 low = [a+c, b+d]
    # vshufpd $0x1, %ymm2, %ymm2, %ymm2  # [b+d, a+c, ?, ?]
    # vaddpd %ymm2, %ymm2, %ymm2          # [a+b+c+d, a+b+c+d, ?, ?]
    # vmovlpd %ymm2, %xmm0  # Wait, xmm0 is alpha!

    # I need to be careful not to clobber xmm0 (alpha) or xmm1 (beta).
    # Let me use xmm3 for the reduction result.

    # OK let me redo this more carefully.
    # ymm2 contains the sum: [a, b, c, d]
    # I want scalar sum = a + b + c + d.

    # Use vextractf128 to get upper half
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = [c, d]
    vaddpd %xmm3, %ymm2, %ymm2      # ymm2 = [a+c, b+d, x, y]

    # Now ymm2 low 128 = [a+c, b+d]
    # Swap and add:
    vshufpd $0x1, %ymm2, %ymm2, %ymm2  # ymm2 = [b+d, a+c, y, x]
    vaddpd %ymm2, %ymm2, %ymm2          # ymm2 = [a+b+c+d, a+b+c+d, x+y, x+y]

    # Now the sum is in the low double of ymm2.
    # I need to multiply by alpha and add beta * C[i][j].

    # C[i][j] is at r9 + j*8
    movq %r11, %rax
    shlq $3, %rax
    addq %r9, %rax        # rax = address of C[i][j]

    # Load C[i][j]
    vmovsd (%rax), %xmm3
    vmulpd %xmm1, %xmm3, %xmm3    # xmm3 = beta * C[i][j]

    # ymm2[0] = dot product, multiply by alpha
    vmovlpd %ymm2, %xmm0          # Wait, xmm0 is alpha!

    # I'm clobbering xmm0. Let me save alpha and beta to the stack or use other registers.
    # Actually, I should save alpha and beta to memory or use dedicated registers.

    # Let me restructure: save alpha and beta to stack or use rbx/r15 etc.
    # Better: at the start, save alpha to memory or in a callee-saved register.
    # Or just reload them each time (they're constant throughout).

    # Let me save alpha and beta to the stack.
