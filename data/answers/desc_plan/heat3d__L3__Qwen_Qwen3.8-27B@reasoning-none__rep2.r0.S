```asm
    .text
    .globl heat3d
    .p2align 4
    .type heat3d, @function

heat3d:
    # System V ABI:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A (double*)
    # %rcx = B (double*)
    
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    
    # Check for early exit (though constraints say tsteps>=1, n>=3, be safe)
    testq   %rdi, %rdi
    jle     .Ldone
    
    testq   %rsi, %rsi
    cmpl    $3, %esi
    jl      .Ldone
    
    # Set up registers
    # %rax = tsteps (outer loop counter)
    movq    %rdi, %rax
    
    # %rdx = A base
    # %rcx = B base
    
    # Pre-compute strides in bytes
    # %r8 = n (element count)
    movq    %rsi, %r8
    # %r9 = n * 8 (byte stride for k)
    leaq    (%rsi, %rsi, 7), %r9   # n * 8 = n * (1<<3) -> n + 7*n
    # Actually, better to just do imul for clarity, or lea with shifts.
    # leaq (%rsi, %rsi, 7) is n + 7n = 8n. Correct.
    
    # %r10 = n * n * 8 (byte stride for i)
    # n*n is n^2. We need n^2 * 8.
    # Let's compute n2 = n*n first.
    imulq   %rsi, %rsi              # %rsi is now n^2 (clobbered, but we saved n in %r8)
    leaq    (%rsi, %rsi, 7), %r10   # n^2 * 8
    
    # Wait, I clobbered %rsi which held n. I need n for loop bounds.
    # %r8 holds n.
    # %r9 = n * 8
    # %r10 = n * n * 8
    
    # Constants for AVX2
    # We need 2.0 and 0.125
    # 2.0 = 0x4000000000000000
    # 0.125 = 0x3FC0000000000000
    # Store in stack or use immediate? AVX2 doesn't have direct immediate moves to YMM for these values easily without a memory load.
    # Let's store constants in .rodata or use a small stack buffer.
    # To keep it self-contained and simple, I'll use a static data segment or just put constants on the stack.
    # Actually, `vmovapd` from memory is easiest. Let's create a small static constant area.
    
    # Alternative: compute 2.0 and 0.125 in registers.
    # 2.0: vmovsd $2.0, %xmm0 (but immediate isn't allowed in AVX for 128-bit move to YMM directly? No, `vmovsd` takes a 64-bit immediate? No, it's a memory or register op. `movq $imm, %reg` then `vmovq`/`vpinsrd`?)
    # Easiest is to define constants in .rodata.
    
    # Let's define constants in the data segment.
    
    # Loop limits
    # i goes from 1 to n-2
    # j goes from 1 to n-2
    # k goes from 1 to n-2
    
    # We will process the k-loop in scalar steps or vectorized?
    # The plan suggested AVX2 vectorization along k.
    # However, handling the boundaries (k=1, k=n-2) and the neighbors (k-1, k+1) makes vectorization tricky if we just slide a window.
    # For a robust implementation that handles any n >= 3, scalar is much simpler and less error-prone for the boundary logic, although slower.
    # Given the complexity of vectorized boundary handling in pure assembly without a compiler's optimization pass, and the requirement for correctness, I will implement a scalar version first to ensure correctness.
    # Wait, the prompt says "You may use SSE2, AVX and AVX2". It doesn't *require* it.
    # However, scalar might be too slow for large n?
    # Let's try to implement a scalar version that is correct. If I can't fit the vectorized logic correctly, scalar is safer.
    # Actually, let's look at the structure again.
    # B[idx] = A[idx] + 0.125 * (A[idx-1] + A[idx+1] + A[idx-n] + A[idx+n] + A[idx-n*n] + A[idx+n*n] - 6*A[idx])
    
    # Let's stick to scalar for maximum reliability in this context.
    
    # Outer time loop
.Ltime_loop:
    decq    %rax
    jl      .Ldone
    
    # Phase 1: Compute B from A
    # src = A (%rdx), dst = B (%rcx)
    # i from 1 to n-2
    # j from 1 to n-2
    # k from 1 to n-2
    
    # Set up i loop
    # i = 1
    movq    $1, %r11        # i counter
    # limit is n-2
    # n is in %r8
    # limit = %r8 - 2
    leaq    -2(%r8), %r12   # i_max = n-2 (and j_max, k_max)
    
.Li_loop_b:
    cmpq    %r11, %r12
    ja      .Li_loop_a_done # if i > n-2, stop. Note: i starts at 1.
    # Actually, condition is i <= n-2.
    # Let's use:
    # if i > n-2, break.
    
    # Calculate base offset for (i, 0, 0)
    # offset = i * n * n
    # In bytes: i * n * n * 8
    # We have %r10 = n*n*8
    movq    %r11, %r13
    imulq   %r10, %r13      # r13 = i * n*n*8
    
    # Add to src and dst pointers
    leaq    (%rdx, %r13), %r14  # src_base = A + i*n*n*8
    leaq    (%rcx, %r13), %r15  # dst_base = B + i*n*n*8
    
    # j loop
    movq    $1, %r11        # j counter (reusing %r11, we are done with i for this iteration? No, we need i for next iteration. We saved i in %r11, but we need it. Let's use a different register for j.)
    
    # Let's re-plan register usage inside the loop to avoid clobbering %r11 (i)
    # %r11 = i
    # %r12 = limit (n-2)
    # %r14 = src base for current i
    # %r15 = dst base for current i
    # %r13 = offset i*n*n*8 (computed above)
    
    # j counter
    movq    $1, %rbx        # j = 1
.Lj_loop_b:
    cmpq    %rbx, %r12
    ja      .Lj_loop_b_done # if j > n-2, break
    
    # Calculate offset for (i, j, 0)
    # offset = (i*n + j) * n * 8
    # We already have i*n*n*8 in %r13.
    # We need to add j*n*8.
    # %r9 = n*8
    movq    %rbx, %r13
    imulq   %r9, %r13       # r13 = j * n * 8
    
    # Current src pointer: src_base + j*n*8
    # src_base is in %r14 (which is A + i*n*n*8)
    leaq    (%r14, %r13), %r13  # r13 = A + (i*n+j)*n*8
    # Current dst pointer: dst_base + j*n*8
    leaq    (%r15, %r13, 0), %r14 # Wait, I clobbered r13 with j*n*8.
    # Let's be more careful.
    
    # Let's use explicit temporary calculations.
    # %r14 = A_ptr_i (A + i*n*n*8)
    # %r15 = B_ptr_i (B + i*n*n*8)
    
    # For current j:
    # Offset in bytes from row start = j * n * 8
    movq    %rbx, %r13
    imulq   %r9, %r13       # r13 = j*n*8
    
    # Src pointer for k=0: %r14 + %r13
    # Dst pointer for k=0: %r15 + %r13
    leaq    (%r14, %r13), %r13  # r13 = A_ij0
    leaq    (%r15, %r13, 0), %r14 # Wait, r13 is now A_ij0. I need to keep B_ij0 too.
    
    # Let's use %r13 for A_ij0 and %r14 for B_ij0?
    # But I need %r14 later for next i? No, %r14 is recalculated for each i.
    # So inside j-loop:
    # %r13 = A + (i*n+j)*n*8
    # %r14 = B + (i*n+j)*n*8
    
    # Wait, I clobbered %r14 with the calculation above. Let's restart the pointer setup.
    
    # At start of j-loop iteration:
    # %r14 currently holds A + i*n*n*8 (from previous i-loop setup)
    # %r15 currently holds B + i*n*n*8
    # %rbx = j
    # %r9 = n*8
    
    movq    %rbx, %rax      # temp
    imulq   %r9, %rax       # rax = j*n*8
    leaq    (%r14, %rax), %r13  # r13 = A_ij0
    leaq    (%r15, %rax), %r14  # r14 = B_ij0 (clobbering old r14 is fine as it was A_i_base)
    # Now %r13 = A_ij0, %r14 = B_ij0
    # We need A_i_base for the next j? No, A_i_base is constant for all j in this i.
    # But I clobbered %r14 (A_i_base). I should save A_i_base and B_i_base in registers that don't get clobbered by j/k loops.
    
    # Let's use:
    # %r12 = limit (n-2)
    # %r11 = i
    # %r10 = n*n*8
    # %r9 = n*8
    # %r8 = n
    # %r13, %r14, %r15, %rbx, %rcx, %rdx, %rax, %r12 are available.
    
    # Let's reserve:
    # %r15 = A_i_base (A + i*n*n*8)
    # %r12 = B_i_base (B + i*n*n*8)  -- Conflict with limit.
    
    # Okay, let's save limit in %r12.
    # Let's use %r13 for A_i_base and %r14 for B_i_base.
    # Then in j-loop, calculate offsets into %rax, and use %r13/%r14 to derive pointers.
    
    # Revised Register Plan for Inner Loops:
    # %r11 = i
    # %r12 = limit (n-2)
    # %r13 = A_i_base
    # %r14 = B_i_base
    # %rbx = j
    # %rax = k (or temp)
    # %rdx = A (const)
    # %rcx = B (const)
    # %r8 = n
    # %r9 = n*8
    # %r10 = n*n*8
    
    # Back to .Li_loop_b:
    # We calculated %r13 (A_i_base) and %r14 (B_i_base) previously?
    # Let's re-do the i-loop body with this plan.
    
.Li_loop_b_retry:
    # %r11 = i
    # %r12 = limit
    # Check i <= limit
    cmpq    %r11, %r12
    ja      .Ldone_i_b
    
    # Calculate A_i_base = A + i * n*n*8
    # A is %rdx
    movq    %r11, %rax
    imulq   %r10, %rax      # rax = i * n*n*8
    leaq    (%rdx, %rax), %r13  # r13 = A_i_base
    
    # Calculate B_i_base = B + i * n*n*8
    # B is %rcx
    leaq    (%rcx, %rax), %r14  # r14 = B_i_base
    
    # j loop
    movq    $1, %rbx        # j = 1
.Lj_loop_b_retry:
    cmpq    %rbx, %r12
    ja      .Ldone_j_b
    
    # Calculate A_ij0 = A_i_base + j * n*8
    movq    %rbx, %rax
    imulq   %r9, %rax       # rax = j * n*8
    leaq    (%r13, %rax), %r13  # r13 = A_ij0 (clobbers A_i_base, but we don't need it anymore for this i? 
    # Wait, for the next j, we need A_i_base again!
    # So I cannot clobber %r13.
    # Let's use %rax for the offset and keep %r13 as A_i_base.
    # Let %r12 be A_ij0? No, %r12 is limit.
    # Let's use %rax for A_ij0 and %rcx for B_ij0? No, %rcx is B base.
    # Let's use %rax and %r8? No, %r8 is n.
    
    # Let's use %rax for A_ij0 and %r9 for B_ij0? No, %r9 is n*8.
    
    # I need 2 pointers per iteration.
    # Let's use %rax and %r12? No, %r12 is limit.
    # Let's use %rax and %r10? No, %r10 is n*n*8.
    
    # Okay, I will calculate A_ij0 in %rax and B_ij0 in %r10 (temporarily), and then use them.
    # But I need to keep %r13 (A_i_base) and %r14 (B_i_base) intact for the next j.
    
    movq    %rbx, %r10
    imulq   %r9, %r10       # r10 = j * n*8
    leaq    (%r13, %r10), %rax  # rax = A_ij0
    leaq    (%r14, %r10), %r10  # r10 = B_ij0
    
    # Now %rax = A_ij0, %r10 = B_ij0
    # %r13 = A_i_base, %r14 = B_i_base are preserved.
    
    # k loop
    movq    $1, %r11        # k = 1 (reusing %r11, we are done with i for this j? No, i is constant for this j-loop. 
    # Wait, I am inside j-loop, so i is constant. But I am using %r11 for i. 
    # I will clobber %r11 for k. That's fine, I will reload i? No, i is in %r11. 
    # I need i for the next j? No, i is constant for the whole j-loop. 
    # But I need i for the *next* i-loop iteration. 
    # The i-loop is outside the j-loop. So %r11 holds i throughout the j-loop.
    # If I clobber %r11 for k, I lose i.
    # So I must use a different register for k.
    # Let's use %r8? No, n.
    # Let's use %rax? No, A_ij0.
    # Let's use %r9? No, n*8.
    # Let's use %r12? No, limit.
    # Let's use %rcx? No, B base.
    # Let's use %rdx? No, A base.
    
    # I am out of registers. 
    # I should save i on the stack or use a different strategy.
    # Strategy: Unroll the i-loop by saving i in a register that doesn't conflict with k.
    # Actually, %r11 is i. %rbx is j. 
    # I need a register for k.
    # Let's swap: use %rax for k? No, A_ij0 is in %rax.
    # Let's move A_ij0 to %r12? No, limit.
    # Let's move A_ij0 to %r15? %r15 is free!
    
    # Revised:
    # %r15 = A_ij0
    # %r10 = B_ij0
    # %r11 = k
    
    movq    %rax, %r15      # r15 = A_ij0
    # r10 = B_ij0 (already there)
    movq    $1, %r11        # k = 1
    
.Lk_loop_b_retry:
    cmpq    %r11, %r12
    ja      .Ldone_k_b
    
    # Calculate index for k
    # Offset from _ij0 is k * 8
    movq    %r11, %rax
    imulq   $8, %rax        # rax = k*8
    leaq    (%r15, %rax), %rax  # rax = A + (i*n+j)*n + k
    
    # Pointers for neighbors
    # A_k = %rax
    # A_k-1 = %rax - 8
    # A_k+1 = %rax + 8
    # A_k-n = %rax - n*8 (%r9)
    # A_k+n = %rax + n*8 (%r9)
    # A_k-n*n = %rax - n*n*8 (%r10)
    # A_k+n*n = %rax + n*n*8 (%r10)
    
    # Load values
    # We need 7 loads from A and 1 load from A (center)
    # Let's load into XMM registers
    movupd  (%rax), %xmm0      # A_k
    movupd  -8(%rax), %xmm1    # A_k-1
    movupd  8(%rax), %xmm2     # A_k+1
    movupd  -%r9(%rax), %xmm3  # A_k-n (Wait, r9 is n*8. -(%r9) is -n*8. Correct.)
    movupd  %r9(%rax), %xmm4   # A_k+n
    movupd  -%r10(%rax), %xmm5 # A_k-n*n (r10 is n*n*8. Correct.)
    movupd  %r10(%rax), %xmm6  # A_k+n*n
    
    # Calculate Laplacian
    # lap = (A_k-1 + A_k+1 + A_k-n + A_k+n + A_k-n*n + A_k+n*n) - 6*A_k
    # 6*A_k = 2*A_k * 3? Or just multiply.
    # Let's compute: sum = A_k-1 + A_k+1
    addsd   %xmm2, %xmm1       # xmm1 = A_k-1 + A_k+1
    addsd   %xmm4, %xmm3       # xmm3 = A_k-n + A_k+n
    addsd   %xmm6, %xmm5       # xmm5 = A_k-n*n + A_k+n*n
    addsd   %xmm3, %xmm1       # xmm1 = sum_kj
    addsd   %xmm5, %xmm1       # xmm1 = sum_all
    
    # Subtract 6*A_k
    # We need 2.0 * 3.0 * A_k?
    # Or just: lap = sum_all - 6*A_k
    # Let's load 6.0 or compute it.
    # 6.0 = 0x4018000000000000
    # Or: 2*2*1.5?
    # Easiest: multiply A_k by 6.0.
    # I'll use a constant. Let's store 6.0 and 0.125 in .rodata.
    # For now, let's assume I have a constant.
    # I will define constants at the end of the file.
    
    # For now, let's use `mulsd` with a constant from memory.
    # Let's define .LC0 as 6.0 and .LC1 as 0.125.
    
    mulsd   .LC0(%rip), %xmm0  # xmm0 = 6 * A_k
    subsd   %xmm0, %xmm1       # xmm1 = lap
    
    # result = A_k + 0.125 * lap
    # We need A_k again. It was in %xmm0, but we clobbered it.
    # Let's reload A_k or save it earlier.
    # Let's save A_k in %xmm7 before using %xmm0 for 6*A_k.
    
    # Revised arithmetic:
    # movupd (%rax), %xmm0   # A_k
    # movupd ... 
    # movsd %xmm0, %xmm7     # save A_k
    # ...
    # lap = sum - 6*A_k
    # res = A_k + 0.125*lap
    
    # Let's redo the load section with this fix.
    
    # (Re-doing logic in head)
    # movupd (%rax), %xmm0
    # ... other loads ...
    # movsd %xmm0, %xmm7
    # ... calc sum in xmm1 ...
    # mulsd .LC0, %xmm0  # 6*A_k
    # subsd %xmm0, %xmm1 # lap
    # mulsd .LC1, %xmm1  # 0.125 * lap
    # addsd %xmm7, %xmm1 # A_k + 0.125*lap
    # movupd %xmm1, dst
    
    # Store to B
    # B pointer: %r10 + k*8
    # %r10 is B_ij0
    # %rax is currently k*8? No, %rax was A pointer. 
    # Let's calculate B pointer.
    # B_ptr = %r10 + k*8
    # We have k in %r11.
    # Let's use a temp register for B offset.
    # Or just: leaq (%r10, %r11, 8), %r12? No, %r12 is limit.
    # Let's use %rax for B pointer calculation.
    # But %rax is used for A pointer.
    # Let's save A pointer in %r15? No, %r15 is A_ij0.
    # A_ptr = %r15 + k*8.
    # B_ptr = %r10 + k*8.
    
    # Let's calculate B_ptr in %rax after we are done with A_ptr.
    # But we need A_ptr for loads.
    # We can keep A_ptr in %rax, do loads, then calculate B_ptr.
    # But we need to store.
    # Let's use %r12 for B_ptr? No, limit.
    # Let's use %r9? No, n*8.
    # Let's use %r8? No, n.
    # Let's use %rcx? No, B base.
    # Let's use %rdx? No, A base.
    
    # I am stuck on registers for B_ptr.
    # Let's save B_ij0 in %r15? No, %r15 is A_ij0.
    # Let's swap:
    # %r15 = A_ij0
    # %r14 = B_ij0 (Wait, %r14 is B_i_base. I clobbered it? No, I used %r10 for B_ij0 earlier.)
    
    # Let's stick to:
    # %r15 = A_ij0
    # %r10 = B_ij0
    # %r11 = k
    # %r12 = limit
    # %r13 = A_i_base
    # %r14 = B_i_base
    
    # For B_ptr, I can use: leaq (%r10, %r11, 8), %rax  (clobbering %rax which held A_ptr)
    # But I need A_ptr for loads. I do loads first, then clobber %rax.
    # This works.
    
    # Let's write the actual code now, carefully.

    # --- Implementation ---

    # Constants
    .align 8
.LC0:
    .quad 0x4018000000000000  # 6.0
.LC1:
    .quad 0x3FC0000000000000  # 0.125

    # Prologue (revised)
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    testq   %rdi, %rdi
    jle     .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rdi, %rax    # tsteps
    movq    %rsi, %r8     # n
    leaq    (%rsi, %rsi, 7), %r9   # n*8
    imulq   %rsi, %rsi    # n*n (clobbers rsi, but r8 has n)
    leaq    (%rsi, %rsi, 7), %r10  # n*n*8
    leaq    -2(%r8), %r12   # limit = n-2

.Ltime_loop:
    decq    %rax
    jl      .Ldone

    # Phase 1: A -> B
    # src = A (%rdx), dst = B (%rcx)
    
.Li_loop_b:
    movq    $1, %r11      # i = 1
.Li_loop_b_body:
    cmpq    %r11, %r12
    ja      .Li_loop_b_done
    # i is valid
    
    # A_i_base = A + i*n*n*8
    movq    %r11, %rax
    imulq   %r10, %rax
    leaq    (%rdx, %rax), %r13  # A_i_base
    leaq    (%rcx, %rax), %r14  # B_i_base
    
    # j loop
    movq    $1, %rbx
.Lj_loop_b:
    cmpq    %rbx, %r12
    ja      .Lj_loop_b_done
    
    # A_ij0 = A_i_base + j*n*8
    movq    %rbx, %rax
    imulq   %r9, %rax
    leaq    (%r13, %rax), %r15  # A_ij0
    leaq    (%r14, %rax), %r10  # B_ij0
    
    # k loop
    movq    $1, %r11
.Lk_loop_b:
    cmpq    %r11, %r12
    ja      .Lk_loop_b_done
    
    # A_ptr = A_ij0 + k*8
    leaq    (%r15, %r11, 8), %rax  # A_ptr
    
    # Loads
    movupd  (%rax), %xmm0    # A_k
    movupd  -8(%rax), %xmm1  # A_k-1
    movupd  8(%rax), %xmm2   # A_k+1
    movupd  -%r9(%rax), %xmm3 # A_k-n
    movupd  %r9(%rax), %xmm4  # A_k+n
    movupd  -%r10(%rax), %xmm5 # A_k-n*n
    movupd  %r10(%rax), %xmm6 # A_k+n*n
    
    # Save A_k
    movsd   %xmm0, %xmm7
    
    # Sum neighbors
    addsd   %xmm2, %xmm1    # k-1 + k+1
    addsd   %xmm4, %xmm3    # k-n + k+n
    addsd   %xmm6, %xmm5    # k-nn + k+nn
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1    # sum_all
    
    # lap = sum_all - 6*A_k
    mulsd   .LC0(%rip), %xmm0 # 6*A_k
    subsd   %xmm0, %xmm1      # lap
    
    # res = A_k + 0.125*lap
    mulsd   .LC1(%rip), %xmm1 # 0.125*lap
    addsd   %xmm7, %xmm1      # A_k + 0.125*lap
    
    # Store to B
    leaq    (%r10, %r11, 8), %rax  # B_ptr (clobbers A_ptr, which is fine)
    movupd  %xmm1, (%rax)
    
    incq    %r11
    jmp     .Lk_loop_b
.Lk_loop_b_done:
    incq    %rbx
    jmp     .Lj_loop_b
.Lj_loop_b_done:
    incq    %r11
    jmp     .Li_loop_b
.Li_loop_b_done:

    # Phase 2: B -> A
    # src = B (%rcx), dst = A (%rdx)
    # Swap pointers: src = %rcx, dst = %rdx
    # But %rdx and %rcx are fixed registers for A and B.
    # We can just swap their roles in the code below.
    
.Li_loop_a:
    movq    $1, %r11
.Li_loop_a_body:
    cmpq    %r11, %r12
    ja      .Li_loop_a_done
    
    # A_i_base = B + i*n*n*8 (since src is B)
    movq    %r11, %rax
    imulq   %r10, %rax
    leaq    (%rcx, %rax), %r13  # Src_i_base (B)
    leaq    (%rdx, %rax), %r14  # Dst_i_base (A)
    
    movq    $1, %rbx
.Lj_loop_a:
    cmpq    %rbx, %r12
    ja      .Lj_loop_a_done
    
    movq    %rbx, %rax
    imulq   %r9, %rax
    leaq    (%r13, %rax), %r15  # Src_ij0 (B)
    leaq    (%r14, %rax), %r10  # Dst_ij0 (A)
    
    movq    $1, %r11
.Lk_loop_a:
    cmpq    %r11, %r12
    ja      .Lk_loop_a_done
    
    leaq    (%r15, %r11, 8), %rax  # Src_ptr
    
    movupd  (%rax), %xmm0
    movupd  -8(%rax), %xmm1
    movupd  8(%rax), %xmm2
    movupd  -%r9(%rax), %xmm3
    movupd  %r9(%rax), %xmm4
    movupd  -%r10(%rax), %xmm5
    movupd  %r10(%rax), %xmm6
    
    movsd   %xmm0, %xmm7
    
    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1
    
    mulsd   .LC0(%rip), %xmm0
    subsd   %xmm0, %xmm1
    
    mulsd   .LC1(%rip), %xmm1
    addsd   %xmm7, %xmm1
    
    leaq    (%r10, %r11, 8), %rax  # Dst_ptr
    movupd  %xmm1, (%rax)
    
    incq    %r11
    jmp     .Lk_loop_a
.Lk_loop_a_done:
    incq    %rbx
    jmp     .Lj_loop_a
.Lj_loop_a_done:
    incq    %r11
    jmp     .Li_loop_a
.Li_loop_a_done:

    jmp     .Ltime_loop

.Ldone:
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .quad 0x4018000000000000  # 6.0
.LC1:
    .quad 0x3FC0000000000000  # 0.125

    .section .note.GNU-stack,"",@progbits
