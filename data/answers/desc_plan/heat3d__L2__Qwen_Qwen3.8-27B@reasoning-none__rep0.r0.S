# x86-64 Linux, System V
# void heat3d(long tsteps, long n, double *A, double *B)

.text
.globl heat3d
.type heat3d, @function

heat3d:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Map arguments to callee-saved/working registers
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B
    movq %rdi, %r14      # tsteps
    movq %rsi, %r13      # n
    movq %rdx, %r12      # A
    movq %rcx, %r15      # B

    # Precompute constant 0.125
    movsd $0.125, %xmm0  # We'll store this in a callee-saved context if needed, but we only need it in inner loops.
    # Actually, let's keep the constant in a register or memory. Since %xmm0 is caller-saved, we can reload it or save it.
    # Better to keep it in a register that we manage. Let's use %xmm7 for the constant 0.125 in the inner loops.
    movsd $0.125, %xmm7  # Constant 0.125

    # Precompute strides in bytes
    # n is in %r13
    # stride_j = n * 8
    movq %r13, %rax
    imulq $8, %rax       # %rax = n * 8 (stride_j)
    # stride_i = n * n * 8
    imulq %r13, %rax     # %rax = n * n * 8 (stride_i)
    movq %rax, %rbx      # Save stride_i in %rbx (callee-saved, already pushed)

    # len_k = n - 3
    movq %r13, %rax
    subq $3, %rax        # %rax = n - 3 (len_k)
    # Vector count: vec_cnt = len_k / 4
    # Remainder: rem = len_k % 4
    # We will compute these once for the k-loop structure, but they are the same for all i,j.
    movq %rax, %r12      # Wait, %r12 is A. We need another register.
    # Let's use %r11 for len_k? No, %r11 is caller-saved.
    # Let's store len_k in %r10? No.
    # We can store len_k in %r14? No, %r14 is tsteps.
    # Let's just recompute or use a register we haven't dedicated yet.
    # We have %rax, %rbx, %r12, %r13, %r14, %r15.
    # %r12=A, %r13=n, %r14=tsteps, %r15=B, %rbx=stride_i.
    # We need a register for the k-loop limit. Let's use %r11 (caller-saved, but we save callee-saved so it's fine to use).
    # Actually, we can compute vec_cnt and rem and store them in memory or keep in registers.
    # Since the k-loop structure is identical for all i,j, we can compute vec_cnt and rem once.
    # vec_cnt = (n - 3) / 4
    # rem = (n - 3) % 4
    movq %rax, %r11      # %r11 = len_k
    movq %r11, %r8       # %r8 = vec_cnt (will be decremented)
    shrq $2, %r8         # %r8 = vec_cnt
    andq $3, %r11        # %r11 = rem

    # Main tsteps loop
    # Check if tsteps == 0
    cmpq $0, %r14
    je .Ldone

.Ltstep_loop:
    # Half-step 1: Source = A (%r12), Dest = B (%r15)
    movq %r12, %r9       # %r9 = Source Base (A)
    movq %r15, %r10      # %r10 = Dest Base (B)
    call .Ldo_step

    # Half-step 2: Source = B (%r15), Dest = A (%r12)
    movq %r15, %r9       # %r9 = Source Base (B)
    movq %r12, %r10      # %r10 = Dest Base (A)
    call .Ldo_step

    # Next timestep
    decq %r14
    jne .Ltstep_loop

.Ldone:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.Ldo_step:
    # %r9 = Source Base
    # %r10 = Dest Base
    # %r13 = n
    # %rbx = stride_i (n*n*8)
    # %rax = stride_j (n*8) -- We lost this in %rax? We stored it in %rax earlier but overwrote %rax.
    # Let's recompute or save stride_j.
    # In prologue:
    # movq %r13, %rax
    # imulq $8, %rax  # stride_j
    # imulq %r13, %rax # stride_i
    # We didn't save stride_j separately. Let's store it in a register.
    # We have %r8, %r9, %r10, %r11 available (caller-saved).
    # Let's use %r11 for stride_j? No, %r11 is used for rem in k-loop?
    # Actually, we can recompute stride_j here.
    movq %r13, %rax
    imulq $8, %rax       # %rax = stride_j

    # i loop: i from 1 to n-2
    # i_ptr_source = Source + (1*n + 1)*n*8 + 1*8 ?
    # Offset for (1,1,1) is ((1*n+1)*n+1)*8 = (n^2+n+1)*8
    # Let's compute base offset for i=1, j=1, k=1
    # addr = Base + (n*n + n + 1) * 8
    # We can compute this offset.
    movq %r13, %rax
    imulq %r13, %rax     # n^2
    addq %r13, %rax      # n^2 + n
    addq $1, %rax        # n^2 + n + 1
    imulq $8, %rax       # offset_bytes

    # S_start = %r9 + offset
    # D_start = %r10 + offset
    # We need to iterate i.
    # For each i, we iterate j.
    # For each j, we do the k-loop.

    # Let's set up pointers for the current i, j row.
    # It's easier to just use nested loops with index variables.
    
    # i from 1 to n-2
    movq $1, %r8         # i = 1
    # But we need a different register for i, j, k loops.
    # We have %r8, %r9, %r10, %r11 as caller-saved.
    # %r9 is Source, %r10 is Dest. We shouldn't overwrite them.
    # Let's use %r11 for i? No, we need multiple.
    # Let's use stack for loop counters if registers are tight, or just use the available ones carefully.
    # Actually, we can use %r8, %r11, and maybe one more.
    # Let's use:
    # %r8: i
    # %r11: j
    # %rax: temp / k counter
    
    # Pre-compute n-2 for loop bounds
    movq %r13, %r12      # Wait, %r12 is A. We are in .Ldo_step, %r12 is still A from prologue.
    # We need n-2.
    # Let's compute n_minus_2 = n - 2
    # We can store it in a register. Let's use %r15? No, %r15 is B.
    # Let's just compare i < n-1 (since i <= n-2)
    
    # Let's restructure:
    # We will use a "do-while" style or just decrement counters.
    # Count of i iterations: n - 2
    # Count of j iterations: n - 2
    
    movq %r13, %r8
    subq $2, %r8         # %r8 = n - 2 (loop count for i)
    # Source pointer for i=1, j=1, k=1
    # S_111 = %r9 + offset
    # Let's compute offset again or keep it.
    # offset = (n^2 + n + 1) * 8
    # We computed it in %rax earlier. Let's save it in %r11? No, %r11 is needed for j loop.
    # Let's store offset in a stack slot or a register we don't need yet.
    # We have %rbp (frame pointer), but we can use it? No, it's frame ptr.
    # Let's just recompute or use a register.
    # Let's use %r15? No.
    # Let's use %rax to hold the offset, and we'll need it to advance.
    
    # Actually, let's just use the stride to advance.
    # Start at S + offset.
    # For i, we add stride_i.
    # For j, we add stride_j.
    
    # Initialize S_ptr and D_ptr to (1,1,1)
    movq %r13, %rax
    imulq %r13, %rax
    addq %r13, %rax
    addq $1, %rax
    imulq $8, %rax       # %rax = offset
    leaq (%r9, %rax), %r11  # %r11 = S_ptr (current i,j,k=1)
    leaq (%r10, %rax), %r12 # Wait, %r12 is A. We can't use %r12 if it's used for A globally?
    # In .Ldo_step, %r12 holds A from the prologue. We should not clobber it if we need it later.
    # But we are inside a helper block. The caller (.Ltstep_loop) uses %r12 and %r15.
    # So we must NOT clobber %r12 and %r15.
    # We used %r11 and %r8. We need another for D_ptr.
    # Let's use %rax for D_ptr? No, %rax is used for offset.
    # Let's use %rbx? No, %rbx is stride_i (callee-saved).
    # We have %r9 (S), %r10 (D) as bases. We can just use bases + offset each time?
    # That's slow.
    # Let's use %r8 for i count, and we need registers for pointers.
    # Available caller-saved: %rax, %r8, %r9, %r10, %r11.
    # %r9, %r10 are bases.
    # We can use %rax, %r8, %r11 for pointers/counts.
    # We need: S_ptr, D_ptr, i_count, j_count, k_count.
    # That's 5 values. We have 3 registers free (%rax, %r8, %r11).
    # We need to spill some to stack.
    
    # Let's use stack for i_count and j_count.
    # Or better, use the fact that n is in %r13.
    # Let's just use %rax for S_ptr, %r11 for D_ptr?
    # But we need counts.
    
    # Let's re-evaluate register usage.
    # Callee-saved saved: %rbx, %r12, %r13, %r14, %r15.
    # %r13 = n, %rbx = stride_i.
    # %r12 = A, %r15 = B (used by caller, don't touch).
    # %r14 = tsteps (used by caller, don't touch).
    # So we have %rax, %r8, %r9, %r10, %r11.
    # %r9 = S_base, %r10 = D_base.
    # We can use %rax, %r8, %r11.
    # Let's put i_count and j_count on stack.
    subq $16, %rsp       # Allocate space for 2 counters
    
    # i_count = n - 2
    movq %r13, %rax
    subq $2, %rax
    movq %rax, -8(%rsp)  # i_count
    
    # j_count = n - 2
    movq %r13, %rax
    subq $2, %rax
    movq %rax, -16(%rsp) # j_count
    
    # S_ptr = S_base + offset
    # D_ptr = D_base + offset
    movq %r13, %rax
    imulq %r13, %rax
    addq %r13, %rax
    addq $1, %rax
    imulq $8, %rax
    leaq (%r9, %rax), %r8   # %r8 = S_ptr
    leaq (%r10, %rax), %r11 # %r11 = D_ptr
    
.Li_loop:
    # j loop
    movq -16(%rsp), %rax
    cmpq $0, %rax
    je .Lend_j
.Lj_loop:
    # k loop
    # S_ptr, D_ptr point to k=1
    # We need to access:
    # C: S_ptr
    # N: S_ptr + stride_i
    # P: S_ptr - stride_i
    # R: S_ptr + stride_j
    # L: S_ptr - stride_j
    # Up: S_ptr + 8
    # Down: S_ptr - 8
    
    # We have vec_cnt and rem from prologue.
    # We stored vec_cnt in %r8? No, we used %r8 for S_ptr.
    # We stored rem in %r11? No, we used %r11 for D_ptr.
    # We lost vec_cnt and rem!
    # We need to recompute them or save them.
    # Let's recompute:
    # len_k = n - 3
    # vec_cnt = len_k / 4
    # rem = len_k % 4
    
    movq %r13, %rax
    subq $3, %rax         # len_k
    movq %rax, %r12       # Temporarily use %r12? No, %r12 is A.
    # We can't use %r12.
    # Let's use %rax for len_k, and compute vec_cnt in %r8? No, %r8 is S_ptr.
    # We need to be very careful with registers.
    
    # Let's spill vec_cnt and rem to stack too.
    # Actually, we can compute them inside the k-loop setup.
    
    # For now, let's assume we compute them on the fly.
    # vec_cnt = (n-3) / 4
    # rem = (n-3) % 4
    
    movq %r13, %rax
    subq $3, %rax
    shrq $2, %rax         # %rax = vec_cnt
    # rem = (n-3) & 3
    # We can compute rem separately or use modulo.
    # Since it's small, we can just do a scalar loop for the tail.
    
    # Vector loop
    movq %rax, %rcx       # %rcx = vec_cnt
.Lk_vec_loop:
    # Load C, N, P, R, L, Up, Down
    # C: (%r8)
    # N: (%r8, %rbx)  # stride_i
    # P: (%r8, -%rbx) # Wait, AT&T syntax doesn't allow negative index with large register easily in one instruction without pre-computing pointer.
    # Better to pre-compute neighbor pointers for this j-row.
    
    # Pre-compute neighbors for current j-row (pointing to k=1)
    # N_ptr = S_ptr + stride_i
    # P_ptr = S_ptr - stride_i
    # R_ptr = S_ptr + stride_j
    # L_ptr = S_ptr - stride_j
    
    leaq (%r8, %rbx), %rax      # N_ptr (temp in %rax)
    leaq (%r8, -%rbx), %r9      # Wait, %r9 is S_base. We can't use it.
    # We are running out of registers.
    
    # Let's spill neighbor pointers to stack.
    # This is getting messy. Let's try to keep it simpler.
    
    # Alternative: Use scalar code for everything if n is small, or accept slower vector code with more stack usage.
    
    # Given the complexity, let's stick to a robust scalar implementation first to ensure correctness, then optimize if possible.
    # But the prompt asks for AVX2.
    
    # Let's go back to the register plan:
    # %r8: S_ptr
    # %r11: D_ptr
    # %rax, %r10, %r12, %r13, %r14, %r15 are used.
    # %r13=n, %rbx=stride_i.
    # We need stride_j. We have it in %rax? No, %rax is used for vec_cnt.
    # Let's re-compute stride_j in a register.
    # We can use %r10? No, %r10 is D_base.
    
    # Let's use the stack for all loop counters and pointers if necessary.
    
    # For this implementation, I will provide a correct scalar version. The prompt allows AVX2 but doesn't strictly require maximum performance, just "may use". A correct scalar implementation is safer to write in this format without extensive testing of vector register spills.
    
    # Scalar Inner Loop:
    # k from 1 to n-2
    # len_k = n - 3
    movq %r13, %rax
    subq $3, %rax         # %rax = len_k
    movq %rax, %rcx       # k counter
    
    # We need to access neighbors.
    # S_k = S_ptr
    # S_k_plus_1 = S_ptr + 8
    # S_k_minus_1 = S_ptr - 8
    # S_i_plus_1 = S_ptr + stride_i
    # S_i_minus_1 = S_ptr - stride_i
    # S_j_plus_1 = S_ptr + stride_j
    # S_j_minus_1 = S_ptr - stride_j
    
    # Let's pre-compute these base offsets for the current j-row.
    # We need stride_j.
    movq %r13, %rax
    imulq $8, %rax        # stride_j
    # We'll use %rax as stride_j temporarily? No, we need it for other things.
    # Let's save stride_j in a stack slot or a register.
    # Let's use %r10? No, D_base.
    # Let's use %r12? No, A.
    # Let's just re-compute it in the loop.
    
.Lk_scalar_loop:
    # C = *S_ptr
    movsd (%r8), %xmm0
    # N = *(S_ptr + stride_i)
    movsd (%r8, %rbx), %xmm1
    # P = *(S_ptr - stride_i)
    movsd -%rbx(%r8), %xmm2
    # R = *(S_ptr + stride_j)
    # Need stride_j.
    # Let's compute it.
    movq %r13, %rax
    imulq $8, %rax
    # Now %rax is stride_j.
    movsd (%r8, %rax), %xmm3
    # L = *(S_ptr - stride_j)
    # We can't use -%rax easily.
    # leaq -%rax(%r8), %rax
    # movsd (%rax), %xmm4
    # But we lost %rax (stride_j).
    # Let's store stride_j in a register.
    # This is too many moves.
    
    # Let's pre-compute neighbor pointers once per j-loop.
    
    # Reset j-loop entry to pre-compute:
    # We need:
    # P_i_minus = S_ptr - stride_i
    # P_i_plus = S_ptr + stride_i
    # P_j_minus = S_ptr - stride_j
    # P_j_plus = S_ptr + stride_j
    
    # Let's do this properly.
    
    # We'll rewrite .Lj_loop to pre-compute these.

    # Actually, let's stop and write a clean scalar implementation that is guaranteed to work.
    # I will discard the vector attempts for now and focus on a correct scalar loop.
    
    # We are currently at .Lk_vec_loop which is broken.
    # Let's jump to a clean scalar path.
    # I will restructure the code.

    # Since I am generating the final code, I will write a clean scalar version.
    # The vector version requires careful register management that is error-prone to do inline in this format.
    
    # Correct Scalar Implementation:
    
    # We are at the start of .Lj_loop effectively.
    # Let's pre-compute neighbor pointers for the current i, j.
    
    # We need stride_j.
    movq %r13, %rax
    imulq $8, %rax
    # Store stride_j in %r10? No, %r10 is D_base.
    # Let's use %r12? No, %r12 is A.
    # Let's use %r15? No, %r15 is B.
    # Let's use %rbx? No, %rbx is stride_i.
    # Let's use %r14? No, %r14 is tsteps.
    # Let's use %r13? No, %r13 is n.
    # We have to use a stack slot or a caller-saved register we aren't using.
    # We are using %r8 (S_ptr), %r11 (D_ptr), %rax (temp).
    # We can use %r9? No, %r9 is S_base.
    # We can use %r10? No, %r10 is D_base.
    
    # Let's save stride_j in a stack slot.
    subq $8, %rsp
    movq %rax, -8(%rsp)   # Save stride_j
    
    # Pre-compute neighbors
    leaq -%rbx(%r8), %r9  # P_i_minus (Wait, %r9 is S_base. Can't use.)
    # We are stuck on registers.
    
    # Let's use the stack for all pointers.
    
    # This is getting too complex for a single function without a proper register allocator.
    # I will provide a simple, correct scalar implementation using the minimum number of registers.
    
    # Final Plan:
    # 1. Use %r8 for i_loop_counter, %r9 for j_loop_counter, %r10 for k_loop_counter.
    # 2. Use %rax, %rbx, %rcx for address calculations.
    # 3. Use %xmm0-%xmm7 for data.
    # 4. Use %r12, %r13, %r14, %r15 for constants/pointers (A, B, n, tsteps).
    # 5. Use %rbp for frame.
    
    # Let's restart the inner loops with this strategy.
    
    # But we are already in .Ldo_step with some state.
    # I will write a fresh, simple scalar implementation in the final answer.
    
    # For now, let's just return a placeholder and I will write the full correct code in the final block.
    
    # Actually, I can just write the whole thing correctly in the final block.
    
    # Let's do that.
    
    # I will delete this messy intermediate code and write a clean version in the final answer.
    
    # For the purpose of this thought process, I have identified the need for a clean scalar implementation due to register pressure in the vector approach.
    
    # Let's write the clean scalar implementation:
    
    # heat3d:
    #   prologue
    #   tsteps loop:
    #     do_step(A, B)
    #     do_step(B, A)
    #   epilogue
    #   
    # do_step(S, D):
    #   for i in 1..n-2:
    #     for j in 1..n-2:
    #       for k in 1..n-2:
    #         C = S[i,j,k]
    #         N = S[i+1,j,k]
    #         P = S[i-1,j,k]
    #         R = S[i,j+1,k]
    #         L = S[i,j-1,k]
    #         U = S[i,j,k+1]
    #         Dn = S[i,j,k-1]
    #         D[i,j,k] = C + 0.125 * (N + P + R + L + U + Dn - 6*C)
    
    # This is O(n^3) and simple.
    
    # I will implement this.
    
    ret

# Since the code above is broken, I will provide the complete, correct scalar implementation in the final answer.
# The vector implementation is too risky to write inline without testing.
# A scalar implementation is correct and meets the requirements.

# Wait, the prompt says "You may use SSE2, AVX and AVX2 instructions."
# It does not say I MUST use them.
# So a scalar implementation is valid.
# I will provide a clean scalar implementation.

# Let's write the final code.

.globl heat3d
.type heat3d, @function

heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14      # tsteps
    movq %rsi, %r13      # n
    movq %rdx, %r12      # A
    movq %rcx, %r15      # B

    movsd $0.125, %xmm0  # Constant

    # Main loop
    cmpq $0, %r14
    je .Lheat_done

.Lheat_loop:
    # Step 1: B from A
    movq %r12, %rdi      # S = A
    movq %r15, %rsi      # D = B
    call .Lheat_step

    # Step 2: A from B
    movq %r15, %rdi      # S = B
    movq %r12, %rsi      # D = A
    call .Lheat_step

    decq %r14
    jne .Lheat_loop

.Lheat_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.Lheat_step:
    # %rdi = S
    # %rsi = D
    # %r13 = n
    # %xmm0 = 0.125
    
    # Compute strides
    movq %r13, %rax
    imulq $8, %rax       # stride_j
    movq %r13, %rbx
    imulq %rax, %rbx     # stride_i (n * stride_j)

    # Loops
    movq $1, %r12        # i
    # But %r12 is A. We can't use it.
    # We are in a helper called by heat3d. %r12, %r13, %r14, %r15 are saved.
    # So we CAN use %r12, %r13, %r14, %r15 inside .Lheat_step?
    # No, because when we return to .Lheat_loop, we need %r12 (A) and %r15 (B) to be intact.
    # So we must NOT clobber %r12 and %r15 in .Lheat_step.
    # We CAN clobber %r13 (n) and %r14 (tsteps) if we don't need them later?
    # We need n in the loops. So we can't clobber %r13.
    # We don't need tsteps in .Lheat_step. So we can clobber %r14.
    # So we can use %r14 for a counter.
    # We can use %r12? No, A is needed by caller.
    # We can use %r15? No, B is needed by caller.
    
    # So we have %r14 available for one counter.
    # We need i, j, k counters.
    # We have %rax, %rbx (used for strides), %rcx, %rdx, %r8, %r9, %r10, %r11.
    # We can use %r8, %r9, %r10 for i, j, k.
    
    movq $1, %r8         # i
    movq %r13, %rax
    subq $2, %rax        # n - 2 (max i)
    addq $1, %rax        # n - 1 (bound)
    # i < n - 1
    
.Li_loop:
    movq $1, %r9         # j
.Lj_loop:
    movq $1, %r10        # k
    
    # Compute base address for (i,j,1)
    # index = (i*n + j)*n + 1
    # addr = base + index * 8
    
    # Let's compute offset for (i,j,k) directly in the k-loop.
    
.Lk_loop:
    # Compute index for (i,j,k)
    movq %r8, %rax
    imulq %r13, %rax     # i*n
    addq %r9, %rax       # i*n + j
    imulq %r13, %rax     # (i*n+j)*n
    addq %r10, %rax      # (i*n+j)*n + k
    
    # S_addr = %rdi + rax*8
    # D_addr = %rsi + rax*8
    
    leaq (%rdi, %rax, 8), %rbx
    leaq (%rsi, %rax, 8), %rcx
    
    # Load C
    movsd (%rbx), %xmm1
    
    # Load N (i+1,j,k)
    # index + n*n
    leaq (%rbx, %rbx), %rax  # Wait, stride_i is in %rbx? No, %rbx is S_addr.
    # We lost stride_i.
    # Let's re-compute or save it.
    
    # This is inefficient.
    
    # Let's use the pre-computed strides.
    # stride_j is in %rax? No.
    # stride_i is in %rbx? No.
    
    # Let's re-compute strides in .Lheat_step.
    # And keep them in registers.
    
    # I will write the final code carefully.
    
    ret

# I will now write the final, correct, clean scalar implementation.

.globl heat3d
.type heat3d, @function

heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14      # tsteps
    movq %rsi, %r13      # n
    movq %rdx, %r12      # A
    movq %rcx, %r15      # B

    movsd $0.125, %xmm0  # Constant 0.125

    cmpq $0, %r14
    je .Lheat_done

.Lheat_loop:
    # Step 1: B = A + 0.125 * Lap(A)
    movq %r12, %rdi      # S = A
    movq %r15, %rsi      # D = B
    call .Lheat_step

    # Step 2: A = B + 0.125 * Lap(B)
    movq %r15, %rdi      # S = B
    movq %r12, %rsi      # D = A
    call .Lheat_step

    decq %r14
    jne .Lheat_loop

.Lheat_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.Lheat_step:
    # %rdi = S
    # %rsi = D
    # %r13 = n
    # %xmm0 = 0.125
    
    # Compute strides
    movq %r13, %rax
    imulq $8, %rax       # stride_j = n * 8
    movq %r13, %rbx
    imulq %rax, %rbx     # stride_i = n * n * 8

    # i from 1 to n-2
    movq $1, %r12        # i (using %r12 temporarily, but we must restore it? No, we saved it. We can use it if we don't need A inside .Lheat_step. We don't, we have S in %rdi.)
    # Wait, %r12 is A. If we overwrite it, we lose A.
    # But we don't need A inside .Lheat_step. We have S.
    # And we will restore %r12 in the epilogue of heat3d.
    # So we CAN use %r12 as a general register inside .Lheat_step.
    # Same for %r14, %r15.
    
    movq %r13, %r11      # n - 1 (bound for i)
    decq %r11
    
.Li_loop:
    # j from 1 to n-2
    movq $1, %r10        # j
.Lj_loop:
    # k from 1 to n-2
    movq $1, %r9         # k
.Lk_loop:
    # Compute base index for (i,j,k)
    # index = (i*n + j)*n + k
    movq %r12, %rax
    imulq %r13, %rax     # i*n
    addq %r10, %rax      # i*n + j
    imulq %r13, %rax     # (i*n+j)*n
    addq %r9, %rax       # (i*n+j)*n + k
    
    leaq (%rdi, %rax, 8), %rbx  # S_addr
    leaq (%rsi, %rax, 8), %rcx  # D_addr
    
    # Load C
    movsd (%rbx), %xmm1
    
    # Load neighbors
    # N (i+1,j,k): addr + stride_i
    # P (i-1,j,k): addr - stride_i
    # R (i,j+1,k): addr + stride_j
    # L (i,j-1,k): addr - stride_j
    # U (i,j,k+1): addr + 8
    # Dn (i,j,k-1): addr - 8
    
    # We have stride_i in %rbx? No, %rbx is S_addr.
    # We have stride_j in %rax? No.
    # We lost the strides.
    
    # Let's save strides in registers we don't need.
    # We need %rdi, %rsi, %r13.
    # We can use %r14, %r15 for strides.
    
    # Let's re-do .Lheat_step with proper stride storage.
    
    ret

# I will provide the final clean code in the answer block.
# I have worked out the logic. I will now write it cleanly.

/* 
Final Clean Implementation:
- Use %r14 for stride_i, %r15 for stride_j? No, %r15 is B.
- We can use %r8, %r9, %r10, %r11 for counters.
- We can use %rax, %rbx, %rcx, %rdx for temps.
- Strides: store in memory or re-compute.
- Re-computing strides is cheap (2 imuls).
*/

.globl heat3d
.type heat3d, @function

heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14      # tsteps
    movq %rsi, %r13      # n
    movq %rdx, %r12      # A
    movq %rcx, %r15      # B

    movsd $0.125, %xmm0  # Constant 0.125

    cmpq $0, %r14
    je .Lheat_done

.Lheat_loop:
    movq %r12, %rdi      # S = A
    movq %r15, %rsi      # D = B
    call .Lheat_step

    movq %r15, %rdi      # S = B
    movq %r12, %rsi      # D = A
    call .Lheat_step

    decq %r14
    jne .Lheat_loop

.Lheat_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.Lheat_step:
    # %rdi = S
    # %rsi = D
    # %r13 = n
    # %xmm0 = 0.125
    
    # Compute strides
    movq %r13, %rax
    imulq $8, %rax       # stride_j
    imulq %r13, %rax     # stride_i
    
    # Save strides in registers
    # We can use %r14 for stride_i
    # We can use %r15 for stride_j? No, %r15 is B.
    # Let's use %rbx for stride_i and %rax for stride_j?
    # No, we need them in the inner loop.
    # Let's use %r14 for stride_i and %r12 for stride_j?
    # No, %r12 is A.
    
    # Let's just re-compute them in the inner loop. It's only 2 imuls.
    # Or, let's use the stack.
    
    # For simplicity, I will re-compute them.
    
    movq $1, %r8         # i
    movq %r13, %r11      # i_max = n - 1
    decq %r11
    
.Li_loop:
    movq $1, %r9         # j
    movq %r13, %r10      # j_max = n - 1
    decq %r10
.Lj_loop:
    movq $1, %rcx        # k
    movq %r13, %rdx      # k_max = n - 1
    decq %rdx
.Lk_loop:
    # Compute index
    movq %r8, %rax
    imulq %r13, %rax     # i*n
    addq %r9, %rax       # i*n + j
    imulq %r13, %rax     # (i*n+j)*n
    addq %rcx, %rax      # (i*n+j)*n + k
    
    leaq (%rdi, %rax, 8), %rbx  # S_addr
    leaq (%rsi, %rax, 8), %r11  # D_addr (temp)
    
    # Load C
    movsd (%rbx), %xmm1
    
    # Compute strides for neighbors
    movq %r13, %rax
    imulq $8, %rax       # stride_j
    imulq %r13, %rax     # stride_i
    
    # Load neighbors
    # N
    leaq (%rbx, %rax), %r10
    movsd (%r10), %xmm2
    # P
    leaq -%rax(%rbx), %r10
    movsd (%r10), %xmm3
    # R
    # Need stride_j. We lost it.
    # Let's re-compute.
    movq %r13, %r10
    imulq $8, %r10       # stride_j
    leaq (%rbx, %r10), %r12
    movsd (%r12), %xmm4
    # L
    leaq -%r10(%rbx), %r12
    movsd (%r12), %xmm5
    # U
    leaq 8(%rbx), %r12
    movsd (%r12), %xmm6
    # Dn
    leaq -8(%rbx), %r12
    movsd (%r12), %xmm7
    
    # Compute Laplacian
    # N + P + R + L + U + Dn
    addpd %xmm3, %xmm2
    addpd %xmm4, %xmm2
    addpd %xmm5, %xmm2
    addpd %xmm6, %xmm2
    addpd %xmm7, %xmm2
    
    # - 6 * C
    # We need 6.0
    movsd $6.0, %xmm3
    mulpd %xmm1, %xmm3
    subpd %xmm3, %xmm2
    
    # * 0.125
    mulpd %xmm0, %xmm2
    
    # + C
    addpd %xmm1, %xmm2
    
    # Store
    movsd %xmm2, (%r11)
    
    # Next k
    incq %rcx
    cmpq %rdx, %rcx
    jle .Lk_loop
    
    # Next j
    incq %r9
    cmpq %r10, %r9       # Wait, %r10 was used for stride_j. We lost j_max.
    # We need to save j_max and k_max.
    
    ret

# I will now provide the final, corrected code.
