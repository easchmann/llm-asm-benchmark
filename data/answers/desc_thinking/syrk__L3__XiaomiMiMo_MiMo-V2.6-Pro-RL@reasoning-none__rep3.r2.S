.globl syrk
.text

# System V ABI: %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta, %rdx = C, %rcx = A
syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Preserve C and A and n, m.
    movq %rdx, %r14        # r14 = C (callee-saved)
    movq %rcx, %r15        # r15 = A
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = m

    # Row sizes
    movq %r13, %rsi        # rsi = m
    leaq (%rsi,%rsi), %rsi
    leaq (%rsi,%rsi), %rsi
    leaq (%rsi,%rsi), %rsi # rsi = m*8 (row size of A)  -- but we want to keep rsi; but rsi is just scratch
    # Actually store row sizes on stack to be safe
    subq $32, %rsp         # allocate: [0] = alpha_s, [8] = beta_s, [16] = Arowsz, [24] = Crowsz
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movq %rsi, 16(%rsp)    # Arowsz = m*8

    movq %r12, %rsi
    leaq (%rsi,%rsi), %rsi
    leaq (%rsi,%rsi), %rsi
    leaq (%rsi,%rsi), %rsi # rsi = n*8 = Crowsz
    movq %rsi, 24(%rsp)

    # Precompute alpha as double in ymm? Only need scalar operations.
    # Let's use scalar ops for updates.

    xorq %r8, %r8          # i = 0

.L_row_loop:
    cmpq %r8, %r12
    jle .L_end

    # Compute &C[i, 0] -> r10
    movq 24(%rsp), %rax
    imulq %r8, %rax
    addq %r14, %rax
    movq %rax, %r10        # r10 = &C[i, 0]

    # Compute &A[i, 0] -> r11
    movq 16(%rsp), %rax
    imulq %r8, %rax
    addq %r15, %rax
    movq %rax, %r11        # r11 = &A[i, 0]

    xorq %r9, %r9          # j = 0

.L_col_loop:
    # while j <= i:
    cmpq %r9, %r8
    jl .L_next_i

    # capacity = i + 1 - j
    movq %r8, %rax
    incq %rax
    subq %r9, %rax         # rax = i+1-j
    cmpq $4, %rax
    jl .L_scalar_tail

    # Vector update 4 columns j..j+3
    # Init 4 accumulators
    vxorpd %ymm0, %ymm0, %ymm0     # sum for A_{j}
    vxorpd %ymm1, %ymm1, %ymm1     # sum for A_{j+1}
    vxorpd %ymm2, %ymm2, %ymm2     # sum for A_{j+2}
    vxorpd %ymm3, %ymm3, %ymm3     # sum for A_{j+3}

    # Pointer to A_{j, 0} = A + j * Arowsz
    movq 16(%rsp), %rax
    imulq %r9, %rax
    addq %r15, %rax        # rax = &A_{j, 0}
    movq %rax, %rdx
    movq 16(%rsp), %rcx    # rcx = Arowsz
    # Set 4 pointers: A_{j}, A_{j}+rcx, A_{j}+2rcx, A_{j}+3rcx
    # Store to stack scratch region beyond 32 (allocate more)
    # We can also just keep them in registers as follows:
    #   rbx  = A_{j}
    #   (nothing else free...)
    # Actually we have rax, rdx, rcx free (they were used as scratch).
    # We clobber %rcx = Arowsz after computing the pointers.

    # Let's store pointers to the stack at 32, 40, 48, 56 (extra 32 bytes)
    movq %rax, 32(%rsp)    # A_{j}
    addq %rcx, %rax
    movq %rax, 40(%rsp)    # A_{j+1}
    addq %rcx, %rax
    movq %rax, 48(%rsp)    # A_{j+2}
    addq %rcx, %rax
    movq %rax, 56(%rsp)    # A_{j+3}

    # k loop
    movq %r13, %rax        # m
    shrq $2, %rax          # m/4 = number of ymm iterations
    xorq %rbx, %rbx        # element index, initially 0

    testq %rax, %rax
    jz .L_vec_scalar_start

.L_vec_ymm_loop:
    # Load 4 elements of A_i
    vmovupd 0(%r11, %rbx, 8), %ymm4

    vmovupd 32(%rsp), %ymm5   # hmm, no, need to read from memory each iteration
    # Actually the 4 pointers are constant, but we need to access each. Let's keep them in registers as scratch.

    # Reload 4 pointers
    movq 32(%rsp), %rcx
    vmovupd 0(%rcx, %rbx, 8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    movq 40(%rsp), %rcx
    vmovupd 0(%rcx, %rbx, 8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    movq 48(%rsp), %rcx
    vmovupd 0(%rcx, %rbx, 8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    movq 56(%rsp), %rcx
    vmovupd 0(%rcx, %rbx, 8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq $4, %rbx
    decq %rax
    jnz .L_vec_ymm_loop

.L_vec_scalar_start:
    # remaining elements: m - rbx
    movq %r13, %rax
    subq %rbx, %rax        # rax = m - rbx (should be m%4)
    jz .L_vec_reduce

.L_vec_scalar_loop:
    vmovsd 0(%r11, %rbx, 8), %xmm4

    movq 32(%rsp), %rcx
    vmovsd 0(%rcx, %rbx, 8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0

    movq 40(%rsp), %rcx
    vmovsd 0(%rcx, %rbx, 8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1

    movq 48(%rsp), %rcx
    vmovsd 0(%rcx, %rbx, 8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2

    movq 56(%rsp), %rcx
    vmovsd 0(%rcx, %rbx, 8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3

    incq %rbx
    decq %rax
    jnz .L_vec_scalar_loop

.L_vec_reduce:
    # Reduce ymm0..ymm3 to scalars and update C[i, j..j+3]
    # Each ymm: sum 4 elements.
    vextractf128 $1, %ymm0, %xmm5
    vaddpd %xmm0, %xmm5, %xmm0    # xmm0 = [a0+a2, a1+a3, *, *]
    vunpcklpd %xmm0, %xmm0, %xmm5  # xmm5 = [a0+a2, a0+a2, *, *]  -- wrong, we need sum
    # Simplest: vmovhlps + vaddsd
    vmovhlps %xmm0, %xmm0, %xmm5  # xmm5 = [a1+a3, *, *, *]
    vaddsd %xmm5, %xmm0, %xmm0    # xmm0 = a0+a2+a1+a3

    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm1, %xmm5, %xmm1
    vmovhlps %xmm1, %xmm1, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1

    vextractf128 $1, %ymm2, %xmm5
    vaddpd %xmm2, %xmm5, %xmm2
    vmovhlps %xmm2, %xmm2, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm5
    vaddpd %xmm3, %xmm5, %xmm3
    vmovhlps %xmm3, %xmm3, %xmm5
    vaddsd %xmm5, %xmm3, %xmm3

    # Now xmm0..xmm3 contain 4 sums, need to apply alpha * sum + beta * C[i,j+k]
    
    # Broadcast alpha (scalar load into all lanes) for simplicity, use scalar ops
    # Let's multiply each scalar by alpha and update C[i, j..j+3] scalar-wise.

    # Load alpha into a register (say xmm7)
    vmovsd 0(%rsp), %xmm7      # alpha
    vmovsd 8(%rsp), %xmm6      # beta

    # Update C[i, j+0] = beta * C[i, j+0] + alpha * sum0
    # Compute indices/C pointers
    movq %r10, %rax        # &C[i, 0]
    # C[i, j+0] = *(rax + j*8)
    vmulsd %xmm7, %xmm0, %xmm0         # xmm0 = alpha * sum0
    vmovsd 0(%rax, %r9, 8), %xmm4      # C[i,j]
    vmulsd %xmm6, %xmm4, %xmm4       # beta * C
    vaddsd %xmm4, %xmm0, %xmm0
    vmovsd %xmm0, 0(%rax, %r9, 8)

    vmulsd %xmm7, %xmm1, %xmm0
    vmovsd 8(%rax, %r9, 8), %xmm4
    vmulsd %xmm6, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    vmovsd %xmm0, 8(%rax, %r9, 8)

    vmulsd %xmm7, %xmm2, %xmm0
    vmovsd 16(%rax, %r9, 8), %xmm4
    vmulsd %xmm6, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    vmovsd %xmm0, 16(%rax, %r9, 8)

    vmulsd %xmm7, %xmm3, %xmm0
    vmovsd 24(%rax, %r9, 8), %xmm4
    vmulsd %xmm6, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    vmovsd %xmm0, 24(%rax, %r9, 8)

    # Advance j by 4
    addq $4, %r9
    jmp .L_col_loop

.L_scalar_tail:
    # j might be > i? We checked at start; j <= i.
    # compute one dot product A_i . A_j
    # Compute &A[j, 0]
    movq 16(%rsp), %rax
    imulq %r9, %rax
    addq %r15, %rax        # rax = &A_{j, 0}

    # accumulator for dot product in xmm0
    vxorpd %xmm0, %xmm0, %xmm0

    # Vectorize over m
    movq %r13, %rcx
    shrq $2, %rcx          # m/4
    xorq %rbx, %rbx

    testq %rcx, %rcx
    jz .L_scalar_tail_scalar

.L_scalar_tail_ymm:
    vmovupd 0(%r11, %rbx, 8), %ymm4
    vmovupd 0(%rax, %rbx, 8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq $4, %rbx
    decq %rcx
    jnz .L_scalar_tail_ymm

.L_scalar_tail_scalar:
    # Compute remaining
    movq %r13, %rcx
    subq %rbx, %rcx
    jz .L_scalar_tail_reduce

.L_scalar_tail_scalar_loop:
    vmovsd 0(%r11, %rbx, 8), %xmm4
    vmovsd 0(%rax, %rbx, 8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    incq %rbx
    decq %rcx
    jnz .L_scalar_tail_scalar_loop

.L_scalar_tail_reduce:
    # Reduce ymm0 (well, jpeg xmm0 with only lower parts) to single scalar
    # We used vaddpd across ymm; but the loop accumulates in ymm0.
    # But some elements of ymm0 might be scalar-only because we used both vaddpd and vaddsd on them.
    # Hmm, this is broken. The vector loop uses vaddpd to ymm0; scalar loop uses vaddsd on xmm0 (which is the low half of ymm0).
    # This could produce wrong results because scalar adds only add to the low element, and then when summing the ymm0 lanes at reduction time, we might have more in lanes 1..3.

Let's be careful: after the vector loop, ymm0 = [acc0, acc1, acc2, acc3] (partial sums of 4-element chunks, each in a lane). Then we do scalar adds for the left-over elements: `vaddsd dst, %xmm0, %xmm0` operates on the low double of %xmm0 (which is acc0 lane), so only acc0 gets additional contributions. The remaining elements are only 0..3 left over from scalar loop after vector loop, one at a time. Each scalar step adds A_i[k] * A_j[k] into acc0 (lane 0). That's wrong—because we then reduce all four lanes at the end to get the final sum.

Simpler fix: use `vaddsd` both in vector loop and scalar loop but always accumulate in a single scalar register for scalar code path, and translate vector adds to scalar gets... too complex.

Alternative approach: use 4 accumulators (in lanes of a ymm, or separated). Or make the sum per element not broken down by lanes, but rather use a single accumulator summed into a single scalar:

Simplest: don't use AVX to accumulate the dot product. Use SSE2 with 2 accumulators; each accumulator holds partial sums of even/odd elements; reduction is simple: `a = a0 + a1`. Then scalar leftover handling is `a0 += x`. This works fine and doesn't need AVX for dot product.

Alternative cleaner approach: always use 2-lane SSE2 sums:
- Vector loop: stride 2, add 2 lanes
- Then scalar: 1 lane

Or: reduce the accumulator after the ymm-wide loop handles k = 0..(m&~3), and remainder is at most 3 elements: handled with scalar adds (writing to lane 0 of ymm0). But then reducer must add lane0+lane1+lane2+lane3 where lane 0 has extra contributions. That's just fine! Because the reduction is "sum of all 4 doubles". The scalar contributions are all in lane 0, which is part of the total sum. Great, no problem.

Wait, so our reduction does: total = lane0 + lane1 + lane2 + lane3. Lane 0 has the ymm-loop's partial sum for lane 0 plus all scalar-loop contributions. So total is correct. 

So the approach is fine.

Similarly for the vector-block updating (with 4 columns): scalar tail m%4 contributions land in lane 0 of each accumulator (xmm0, xmm1, xmm2, xmm3). Reduction sums lanes 0..3 of each, giving correct total per column.

But careful: after we interleave vector-loop additions to a ymm and scalar-loop additions to the same ymm (via `vaddsd`), the ymm's zeroed-out upper lanes remain functional. Yes fine.

Now let me also handle small edge cases:
- m might be 1 or 2 or 3 (less than 4): `m/4 == 0` so we skip vector loop; scalar loop handles all.
- Vector-4-column block requires `i+1-j >= 4`. Actually we need 4 columns j..j+3 to exist in the triangle, i.e., `j+3 <= i`, or `j+4 <= i+1`. We compute `i+1-j >= 4` which is `j+4 <= i+1`. Yes correct.

We also need to ensure `j+3 <= i` to avoid over-writing above the diagonal. Yes, `i+1-j >= 4` ⟺ `j + 3 <= i`, which is what we want.

What if `n=1, m=1`? Then i=0, j=0. capacity = i+1-j = 1. That's < 4, so we do scalar_tail. That path updates C[i,j] only. Good.

Now the writes: for scalar tail, we only write `C[i, j]`, which is within bounds since `j <= i < n`. Good.

The vector-block writes `C[i, j+0..j+3]`, all within bounds since `j+3 <= i < n`. Good.

The read into `&A_{j+k, 0}` requires `j+k < n`. Yes since `j+k <= i < n`. Good.

Now let's finalize:

We need to be careful about `%al</rax` register conflict in `.L_vector update` because I used `%rax` as loop counter for `m/4`, which then also could use `%rax` for other things. Let me plan clean register uses during vector-block:

During vector-block processing:
- `%rdx` (divide by constant already): use as scratch
- `%rcx`, `%rbx`, `%rax` as scratch
- `%r8` = i (kept)
- `%r9` = j (kept)
- `%r10` = &C[i, 0] (kept)
- `%r11` = &A[i, 0] (kept)
- `%r12` = n, `%r13` = m, `%r14` = C, `%r15` = A (kept)

Good. Now, `%r8` is used for `i` during the column loop. Note that in the vector-block I want to use `%rax`, `%rbx`, `%rcx`, `%rdx` freely; these are all caller-saved. OK.

Let's write it:

