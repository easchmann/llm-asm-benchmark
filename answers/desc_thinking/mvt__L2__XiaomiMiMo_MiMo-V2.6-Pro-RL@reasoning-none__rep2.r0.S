.globl mvt
.text
mvt:
    # Arguments:
    # rdi: n
    # rsi: x1
    # rdx: x2
    # rcx: y_1
    # r8:  y_2
    # r9:  A

    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = x1
    movq %rdx, %r14      # r14 = x2
    movq %rcx, %r15      # r15 = y_1
    movq %r8, %rbx       # rbx = y_2
    movq %r9, %rbp       # rbp = A

    # Loop over i (j) from 0 to n-1
    xorq %r10, %r10      # i = 0
.Louter_loop:
    cmpq %r12, %r10
    jge .Ldone

    # Initialize sum1 = x1[i], sum2 = x2[i]
    vmovsd (%r13, %r10, 8), %xmm0
    vmovsd (%r14, %r10, 8), %xmm1

    xorq %rdi, %rdi      # k = 0

    # Scale offsets
    leaq (%r12, %r12, 2), %rax  # rax = 3n
    shlq $3, %rax                # rax = 24n
    movq %r12, %rsi
    shlq $2, %rsi                # rsi = 32n (for inner stride 32n)

    # Inner loop over chunks of 4
.Linner_loop_4:
    # Remaining = n - k
    movq %r12, %rcx
    subq %rdi, %rcx
    cmpq $4, %rcx
    jl .Lremainder

    # Load y_1[k:k+4] and y_2[k:k+4] (Temp registers: xmm2, xmm3)
    vmovupd (%r15, %rdi, 8), %ymm2
    vmovupd (%rbx, %rdi, 8), %ymm3

    # Process Column 1 (k+0)
    leaq (%rdi), %r8
    vmovsd 0(%r10, %r8, 8), %xmm4
    vmulpd %ymm2, %ymm4, %ymm4 # y_1[k+0] * val
    vaddpd %ymm4, %ymm0, %ymm0 # sum1 += ...
    
    vmovsd (%rbp, %r8, 8), %xmm4 # Wait, A offset needs care. 
    # A[i*n + j_start]. Base is rbp + i*n*8.
    # Reload Base Offset cleanly for row calculations after initial calc? 
    # We can just reuse rbp offset or add offsets to r13/r14? 
    # r13/x1 and r14/x2 vectors usually depend on i*n. 
    
    # Let's adjust x1 and x2 pointers to include Row Offset ONCE at start of outer loop.
    # Re-structure: Calculate Row Base Offset at Loop Start.
    jmp .Lnew_logic

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.Lnew_logic:
    # r10 = i
    # r12 = n
    # r13 = x1_base
    # r14 = x2_base
    # r15 = y_1
    # rbx = y_2
    # rbp = A_base

    # Calc Row Offset = i*n*8
    movq %r10, %rax
    imulq %r12, %rax
    shlq $3, %rax
    leaq 0(%rbp, %rax), %r12 # r12 = &A[i*n] (Row Base)
    leaq 0(%r13, %rax), %r13 # r13 = &x1[i] (Correct base for row)
    leaq 0(%r14, %rax), %r14 # r14 = &x2[i] (Correct base for row)
    
    # Restore n to r12? No, Y array access needs n stride.
    # We need n in r15 for Y3 stride?
    # Let's swap registers to fit Y strides.
    # r10 = i
    # r12 = A_row_base
    # r13 = x1_ptr (row)
    # r14 = x2_ptr (row)
    # r15 = y1_ptr (base)
    # rbx = y2_ptr (base)
    # rbp = A_base (unused in inner, just kept)
    # r8  = y3_ptr (temp)
    
    # Where is n? We need n * 8 for Y[3].
    # We can store n in `ds` or `es`? No, 64-bit.
    # We can use `r11`. r11 is caller-saved (scratch). 
    movq %rdi, %r11 # r11 = n. Wait, rdi is x1 argument.
    # We need saved n.
    # The instruction `lea (%r12, %r12, 2)` was n. 
    # Let's assume `r12` at Louter_loop was n.
    # We need to save n before overwriting r12.
    
    # CORRECTION: Use `rbp` for n? `rbp` is A_base. 
    # We just need `rbp` in `r9` (r9 was A_base).
    # Let's move `A_base` to `r9` at start.
    # And `n` to `rbp`.
    
    # RE-INITIALIZING REGISTERS FOR CLEAN IMPLEMENTATION
    jmp .Lclean_entry

.Lclean_entry:
    # Standard Prologue
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %rbp  # rbp = n
    movq %rsi, %r12  # r12 = x1
    movq %rdx, %r13  # r13 = x2
    movq %rcx, %r14  # r14 = y1
    movq %r8,  %r15  # r15 = y2
    movq %r9,  %rbx  # rbx = A_base

    # Loop i
    xorq %r10, %r10 # i = 0
.Louter:
    cmpq %rbp, %r10
    jge .Lclean_exit

    # Offset = i*n*8
    movq %r10, %rdi
    imulq %rbp, %rdi
    shlq $3, %rdi
    
    vmovsd (%r12, %rdi), %xmm0 # x1[i]
    vmovsd (%r13, %rdi), %xmm1 # x2[i]
    
    leaq (%rbx, %rdi), %r8  # r8 = &A[i*n] (A_row_ptr)
    
    xorq %r9, %r9 # j = 0

    # Strides
    leaq (%rbp, %rbp, 2), %rcx # rcx = 3n
    shlq $3, %rcx              # rcx = 24n
    leaq (%rbp, %rbp, 2), %rdx # rdx = 3n
    shlq $2, %rdx              # rdx = 32n

.Linner:
    # Remaining
    movq %rbp, %rax
    subq %r9,  %rax
    cmpq $4, %rax
    jl .Ltail

    # Loads y1[j:j+3], y2[j:j+3]
    vmovupd (%r14, %r9, 8), %ymm2
    vmovupd (%r15, %r9, 8), %ymm3

    # Column k+0 (j)
    leaq (%r9), %rdi
    vmovsd 0(%r8, %rdi, 8), %xmm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    vmovsd (%rbx, %rsi, 0), %xmm4  # A[0 + j]
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    
    # Column k+1 (j+1)
    leaq 1(%r9), %rdi
    leaq (%rbp, %rsi), %rsi # Step base by n to get A[1 + j]
    # Wait, for col 1 (k+1), A[k*n+j] is base + 1*n + j.
    # base is rbx.
    # We need offset for k.
    # offset(k) = k*n*8.
    # We can update rsi (paper scratch) or compute? 
    # Use `rsi` as A_col_offset_scratch = k*n*8.
    # At inner start, `rsi` = j*n*8? No, j is index.
    
    # Re-implement inner 4x4 explicitly with direct addressing.
    jmp .Lhigh_perf

.Lhigh_perf:
    # r9 = j (0, 4, 8...)
    # rbp = n
    
    # Strides
    leaq (%rbp, %rbp, 2), %rcx # 3n
    shlq $3, %rcx              # 24n
    shlq $2, %rbp              # 32n (Overwrite n? No, we need n for tail cmp).
    # r10 is i, r12, r13, r14, r15, rbx (base)
    
    # Let's recalculate strides in registers and not clobber n.
    # r12 (n copy used? rbp is n).
    # rcx = 3n*8
    # rdx = 4n*8
    
    # Loop body
    # vmovupd y1[j:j+3]
    vmovupd (%r14, %rsi, 8), %ymm2
    vmovupd (%r15, %rsi, 8), %ymm3
    
    # Col 1 (j+0)
    # offset(j) = j
    vmovsd 0(%r10, %rdi, 8), %xmm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    vmovsd (%rbx, %rdi, 8), %xmm4
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    
    # Col 2 (j+1)
    # offset(j+1) = j+1*n? No. A[i*n + j+1]?? No.
    # We are iterating columns of A for fixed row i.
    # A[i*n + k] for A y1. A[k*n + i] for A^T y2.
    # 
    # My previous logic: "A^T y2 is sum over i of A[k*n+i] * y2[i]"
    # This outer loop `i` does NOT work for the transpose sum.
    # The transpose sum requires iterating over `k` (row of A) for fixed `i` (component of x).
    # 
    # Correct Inner Loop:
    # for i in 0..n:
    #    sum1 = x1[i]
    #    sum2 = x2[i]
    #    for k in 0..n:
    #        sum1 += A[i*n + k] * y1[k]
    #        sum2 += A[k*n + i] * y2[k]  <-- This is the tricky part.
    # 
    # Accessing A[k*n + i] for k=0, 1, 2, 3...
    # A[0*n + i]
    # A[1*n + i]
    # A[2*n + i]
    # ...
    # These are strided by n*8.
    # 
    # So, for a vector of 4 k's (k, k+1, k+2, k+3):
    # We need A[k*n+i], A[(k+1)*n+i], A[(k+2)*n+i], A[(k+3)*n+i].
    # These are located at A_base + (k*n+i)*8, A_base + (k*n+i)*8 + n*8, etc.
    # They are NOT contiguous in memory! They are strided.
    # 
    # VecStrided Load used: `vgatherdpd` allows loading strided values.
    # Indices: 0, n, 2n, 3n.
    # Base j: i (pointer to A[i]).
    # 
    # So we need a gather for the Transpose part.
    # 
    # A y1 part: A[i*n + k] for k..k+3. These ARE contiguous (row i).
    # We can load them with a regular `vmovupd`.
    # 
    # So the unrolling must handle:
    # 1. Load A_row (contiguous) -> multiply by y1_vec -> add to sum1.
    # 2. Gather A_col (strided) -> multiply by y2_vec -> add to sum2.
    # 
    # This is computationally more expensive (gather is slow).
    # 
    # Is there a faster way?
    # Rewrite as j (column) loop?
    # x1 += sum_j col_j(A) * y1[j]   (Outer j, inner i)
    # x2 += sum_j row_j(A) * y2[j]   (Outer j, inner i)
    # 
    # This changes x1/x2 writes to be vectorized!
    # x1_vec += A_col * y1[j]
    # x2_vec += A_row * y2[j]
    # 
    # This is much better!
    # Loop j (0..n):
    #    s1 = y1[j] (broadcast)
    #    s2 = y2[j] (broadcast)
    #    Load A_col_j (x1 result vector): A[0*n+j], A[1*n+j] ... (Strided!)
    #    Load A_row_j (x2 result vector): A[j*n+0], A[j*n+1] ... (Contiguous)
    # 
    # So we Gather A_col, We Load A_row.
    # 
    # But we have to write back x1 and x2 at the end?
    # No, we can load x1, x2 into registers and keep them there if n <= 4? 
    # If n is large, we must traverse x1, x2 in blocks.
    # 
    # Let's stick to `i` loop (Row loop) and handle the gather in the inner.
    # It is safer for non-overlap and memory access patterns (x1/x2 loaded once).
    # 
    # Logic:
    # Outer i (0..n):
    #   Sum1 = x1[i]
    #   Sum2 = x2[i]
    #   Inner k (0..n by 4):
    #     Load A_row (Contiguous 4*double): A[i*n + k]
    #     Load y1 (Contig 4)
    #     Sum1 += A_row * y1
    #     
    #     Gather A_col (Strided 4*double): A[k*n + i], A[(k+1)*n + i] ...
    #     Load y2 (Contig 4)
    #     Sum2 += A_col * y2
    #   Store x1[i] = Sum1
    #   Store x2[i] = Sum2
    # 
    # This works perfectly and uses the required insts.
    # The Gather indices are 0, n, 2n, 3n.
    # We need to set up these indices once or scale them.
    # Indices are 64-bit for Aptr (if used as ptr) or 32-bit for offset.
    # `vgatherdpd` uses 32-bit indices.
    # Indices: 0, n*8, 2n*8, 3n*8.
    # 
    # Let's implement this.

    jmp .Lstart_v3
.Lstart_v3:
    # Arguments
    # rdi: n
    # rsi: x1
    # rdx: x2
    # rcx: y1
    # r8:  y2
    # r9:  A
    
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %rbp # n
    movq %rsi, %r12 # x1
    movq %rdx, %r13 # x2
    movq %rcx, %r14 # y1
    movq %r8,  %r15 # y2
    movq %r9,  %rbx # A_base
    
    xorq %r10, %r10 # i = 0
.Lloop_i:
    cmpq %rbp, %r10
    jge .Lexit_v3
    
    # Load x1[i], x2[i]
    vmovsd (%r12, %r10, 8), %xmm0
    vmovsd (%r13, %r10, 8), %xmm1
    
    # Inner k
    xorq %rdi, %rdi # k = 0
    
    # Stride for Gather Indices
    # indices = [0, n, 2n, 3n] * 8 (bytes) ? No, indices for gather are elements count? 
    # `vgatherdpd` uses 32-bit indices (elements). Base ptr + index*8.
    # So indices must be 0, n, 2n, 3n.
    # Vector of indices: %ymm15 = [0, n, 2n, 3n]
    # Vector of increments: %ymm14 = [4, 4, 4, 4]
    
    # Setup Vector Constants (Once per call is better, but inside is safe).
    # Using ymm for index math is overkill? n is int/long.
    # Better: just calculate the 4 pointers manually and use Gather with constant indices? 
    # Or build the vector in ymm.
    
    # ymm15 = 0, n, 2n, 3n
    vmovddup %xmm0, %ymm15 # Clear? No.
    
    # Loading constants with AVX2 immediates doesn't have `vli` simple form.
    # We can use scalar to vector moves.
    
    # Let's use `k` loop and calculate indices in `rdi-offset` vars.
    # Actually, `vgatherdpd` indices are relative to the base pointer passed.
    # We pass `A_ptr = &A[i]` (Current element in row).
    # Indices needed: 0, n, 2n, 3n.
    # We can just use 64-bit scalar registers to handle the gather?
    # Tu use `vgatherdpd`, we need a vector of indices.
    
    # Plan:
    # Compute Indices Vector `%ymm15` = [0, n, 2n, 3n].
    # Compute Inc Vector `%ymm14` = [4, 4, 4, 4] (k increment).
    
    # Constructing ymm15:
    # We can load n into every lane and shift? 
    # Or just use `vpaddq` with dependency?
    # Simple way:
    # ymm2 = [0, 0, 0, 0]
    # ymm3 = [n, n, n, n]
    # ymm15 = [0, n, 2n, 3n]
    # This is expensive to do every i.
    # We can do it once at start of function?
    # The problem is `n` is runtime.
    # Only built once per call.
    
    # Let's initialize vectors at `Lstart_v3`.
    jmp .Linit_vec
.Linit_vec:
    # ... Code to init vectors ...
    
    # ... Back to loop ...
    
    # Inner loop structure:
    # while k < n:
    #   if n - k < 4: tail
    #   Copy y1[k:k+3], y2[k:k+3] to ymm.
    #   
    #   Load A_row: A[i*n + k] .. k+3.
    #     Base: A_base + (i*n+k)*8
    #     Offset: 0, 8, 16, 24
    #   
    #   Gather A_col: A[k*n + i] .. k+3.
    #     Base: A_base + i*8.
    #     Indices: 0, n, 2n, 3n (added to k*n).
    #     Indices = k*n, k*n+n, ...
    #     This means we add `k*n` to the base index vector?
    #     Or `k` to the index vector (which has `n` step)?
    #     If base index vector is [0, n, 2n, 3n].
    #     Current offset is k*n.
    #     We need [k*n, (k+1)*n, ...] = [k*n, k*n+n, ...]
    #     So we add `k*n` to the vector `[0, n, 2n, 3n]`?
    #     Vector is `[0, n, 2n, 3n]`. Add `k*n` scalar broadcast?
    #     [k*n, k*n+n, k*n+2n, k*n+3n]. Yes.
    
    # Correct.
    
    .line_seperator {}
    # This logic is very complex to fit in one double logic.
    
    # SIMPLIFICATION:
    # Since n is runtime, and ymm registers are limited.
    # Algorithm:
    # 1. Scalar loop over i.
    # 2. Inner loop over k (contiguous chunks of 4).
    # 3. Use `vmovupd` for A_row (contiguous).
    # 4. Use `vgatherdpd` for A_col (strided).
    
    # Registers:
    # rbp = n
    # r10 = i
    # rdi = k
    # rbx = A_base
    # r12 = x1, r13 = x2, r14 = y1, r15 = y2
    
    # ymm10 = [0, n, 2n, 3n] (Constant)
    # ymm11 = [4*n, 4*n, 4*n, 4*n] (Increment for k=4 steps? No, indices are `k*n`).
    # Wait, indices are `k*n + 0, k*n + n, ...`.
    # As `k` increments by 4 (k, k+4, k+8).
    # `k*n` jumps by `4*n`.
    # So the "Index Accumulator" `ymm2` must be incremented by `4*n` (which is `rcx`?).
    
    # Let's refine the indices construction.
    # We want indices: `k*n`, `k*n+n`, `k*n+2n`, `k*n+3n`.
    # `ymm2` starts at `0, n, 2n, 3n`.
    # Each 4-iteration, we add `4*n` to all elements of `ymm2`.
    # When `k` reaches ends, `ymm2` holds k*n offsets.
    
    # This works.
    
    # Sub-case: Tail handling.
    # If remaining < 4.
    # We just use scalar gathers or simple loads? 
    # Scalar is safer for tail.
    
    # Result Calculation:
    # s1_v (ymm0) = A_row * y1_v
    # s2_v (ymm1) = A_col * y2_v
    # _mm256_hadd_pd(results) -> [s1a+s1b, s2a+s2b, s1c+s1d, s2c+s2d]
    # then swap 128-bit lanes:
    # [s1a+s1b, s2a+s2b, s1c+s1d, s2c+s2d] ?
    # Let's use `vhaddpd` then `vperm2f128`?
    # Or simply `vaddsub`? No.
    # 
    # Simpler sum at end of inner loop (accumulation in xmm/xmm):
    # We can keep accumulators in `xmm0` and `xmm1` (scalar `sd`).
    # At each step, `vmovsd` up? No.
    # 
    # Use Double Vector Accumulators `ymm_sum1` and `ymm_sum2`?
    # We are summing into `x[i]`.
    # `x[i]` is scalar.
    # We can sum vectors in `ymm0`, `ymm1` at the end of inner loop?
    # 
    # Accumulate:
    # ymm0 += A_row * y1
    # ymm1 += A_col * y2
    # After Loop:
    # Horizontal add ymm0 -> scalar.
    # Horizontal add ymm1 -> scalar.
    
    # Implementation of horizontal add efficiently:
    # vextractf128 $1, %ymm0, %xmm2  (High part)
    # vaddpd %xmm0, %xmm2, %xmm0     (Add high to low)
    # vpermilpd $1, %xmm0, %xmm2     (Swap Quadwords)
    # vaddsd %xmm0, %xmm2, %xmm0     (Add scalars)
    
    # This is standard.
    
    # Let's write the code.

    jmp .Lcode_v4
.Lcode_v4:
    # Setup
    
    # ...
    
    # Error in reasoning check:
    # A^T y2 = sum_k A[k*n + i] * y2[k].
    # Indices are column strides k*n + i.
    # For a fixed i (scalar register), we iterate k (vector 4).
    # k*n added to i.
    # So `ptr = A_base + i*8`.
    # indices [0, n, 2n, 3n]. Added by `k*n`.
    # Correct.
    
    # Wait.
    # The problem statement: "x1 = x1 + A y_1 and x2 = x2 + A^T y_2".
    # A is n x n.
    # A y1 is matrix vector. Row i of A dot y1.
    # A^T y2. Column i of A dot y2? No.
    # (A^T y2)_i = sum_j (A^T_ij) y2_j = sum_j A_ji y2_j.
    # This is Column i of A dot y2.
    # Sum over j (0..n) of A[j*n + i] * y2[j].
    # Yes, this matches `A_col` logic.
    
    # One tricky thing:
    # A pointer `rdi, rdx...` might change?
    # No, we use longs.
    
    # Constraints:
    # "Do not call any other function."
    # "Use SSE2, AVX, AVX2."
    # "Export with .globl mvt."
    
    # Ready to write.

    jmp .Lreal_main
.Lreal_main:
    # Global Label
    .globl mvt
    # Wait, .globl must be outside.
    
    # Parser simulation:
    # Input args:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y1
    # r8  = y2
    # r9  = A
    
    # Let's produce clean code.

    jmp .Lend
.Lend:
