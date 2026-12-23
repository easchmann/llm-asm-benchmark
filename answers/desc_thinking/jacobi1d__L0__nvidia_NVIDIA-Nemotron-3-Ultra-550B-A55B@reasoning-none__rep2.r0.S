#include <x86intrin.h>

.section .text
.global jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    movq %rdi, %r15         # r15 = tsteps
    movq %rsi, %r14         # r14 = n
    movq %rdx, %r12         # r12 = A
    movq %rcx, %r13         # r13 = B

    # Check if n < 3 or tsteps == 0 (should not happen per spec, but safe)
    cmpq $3, %r14
    jl .L_end
    testq %r15, %r15
    jz .L_end

    # Precompute constants
    vmovss .LC0(%rip), %xmm0       # Load 1.0/3.0
    vbroadcastss %xmm0, %ymm0      # Broadcast to YMM0 (divisor)

    # Calculate loop bounds
    # Vectorized loop processes 4 doubles (32 bytes) per iteration
    # Scalar loop processes remaining elements
    # We need at least 4 elements in [1, n-2] to vectorize: n-2 >= 4 => n >= 6
    leaq -2(%r14), %rax            # rax = n - 2 (number of interior elements)
    cmpq $4, %rax
    jl .L_scalar_only_setup

    # Vectorizable part exists
    # Compute number of vector iterations: floor((n-2)/4)
    movq %rax, %r11
    shrq $2, %r11                  # r11 = vector_iterations = (n-2) / 4
    # Compute start address for vector loop (A+1, B+1)
    leaq 8(%r12), %r8              # r8 = &A[1]
    leaq 8(%r13), %r9              # r9 = &B[1]
    # Compute end address for vector loop
    leaq (%r8, %r11, 32), %r10     # r10 = &A[1] + vector_iterations * 32 = end of vector loop

.L_tstep_loop:
    # --- Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ---
    # Vectorized loop
    movq %r8, %rdi                 # rdi = src_A_cur = &A[1]
    movq %r9, %rsi                 # rsi = dst_B_cur = &B[1]

    # Load first element for "prev" (A[0])
    vmovsd (%r12), %xmm1           # xmm1 = A[0]
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 # ymm1 = [A[0], A[0], 0, 0] -> shuffle later? 
    # Better: Use vpermilpd or vperm2f128. 
    # Let's load A[0] into a register and use it for the first iteration's left neighbor.
    # For vector loop, we need A[i-1], A[i], A[i+1].
    # We can load A[i] (cur), A[i+1] (next), and keep previous A[i] as prev.
    
    vmovupd (%rdi), %ymm2          # ymm2 = A[1..4] (current)
    vmovupd 32(%rdi), %ymm3        # ymm3 = A[5..8] (next)
    # For first iteration, prev = A[0..3]? No, A[0] is scalar.
    # We need A[0], A[1], A[2], A[3] for first vector B[1..4].
    # A[0] is replicated for first lane.
    
    # Construct ymm_prev for first iteration: [A[0], A[1], A[2], A[3]]
    vmovsd (%r12), %xmm4           # Load A[0]
    vperm2f128 $0x00, %ymm2, %ymm2, %ymm4 # Not right.
    # Use vinsertf128 and vpermilpd?
    # Simpler: Load A[0..3] using vmovupd (%r12) -> gets A[0], A[1], A[2], A[3].
    # But A[0] is boundary, A[1..3] are interior.
    # The vector loop starts at i=1 (index 1). 
    # We need A[0], A[1], A[2], A[3] for B[1].
    # We need A[1], A[2], A[3], A[4] for B[2].
    # ...
    # We need A[k-1], A[k], A[k+1], A[k+2] for B[k..k+3].
    
    # So for vector iteration k (processing B[k..k+3]):
    # Load A[k-1 .. k+2] (4 elements)
    # This overlaps loads.
    
    # Optimized loading strategy:
    # Load 3 vectors: A[k-1..k+2], A[k..k+3], A[k+1..k+4]
    # Sum them.
    
    # Let's restart vector loop logic.
    # rdi = &A[1] (start of interior)
    # We need to load A[0] for first iteration.
    
    vmovupd (%r12), %ymm5          # ymm5 = A[0], A[1], A[2], A[3] (Load A[0..3])
    vmovupd (%rdi), %ymm6          # ymm6 = A[1], A[2], %A[3], A[4] (Load A[1..4])
    vmovupd 32(%rdi), %ymm7        # ymm7 = A[5], A[6], A[7], A[8] (Load A[5..8])
    
    # We need A[4] for ymm6? ymm6 loaded from A[1] contains A[1..4]. Correct.
    # ymm5 contains A[0..3].
    # ymm7 contains A[5..8].
    # We are missing A[4] in ymm5/ymm6 context for next step? No.
    # Iteration 1 (B[1..4]): needs A[0..3], A[1..4], A[2..5].
    # We have A[0..3] (ymm5), A[1..4] (ymm6).
    # Need A[2..5]. We have A[5..8] in ymm7. We need A[2..5].
    # Can construct from ymm6 (A[1..4]) and ymm7 (A[5..8]) -> A[2..5] is high half of ymm6 + low half of ymm7.
    # vperm2f128 $0x21, %ymm6, %ymm7, %ymm8 -> ymm8 = [A[3], A[4], A[5], A[6]]? No.
    # vperm2f128 mask: src1[127:0] | src2[127:0] -> dst[127:0]; src1[255:128] | src2[255:128] -> dst[255:128]
    # $0x21 = 00 10 00 01 -> dst[127:0] = src1[255:128] (high half of ymm6 = A[3], A[4])
    #                       dst[255:128] = src2[127:0] (low half of ymm7 = A[5], A[6])
    # Result: A[3], A[4], A[5], A[6]. We need A[2], A[3], A[4], A[5].
    
    # This shuffle approach is messy for 3-point stencil with AVX2 (no AVX-512 valignd).
    # Better: Scalar loop for boundaries + Vector loop for aligned interior?
    # Or just use vmovupd overlapping loads.
    # Load A[i-1], A[i], A[i+1] separately for each vector chunk.
    # Since we process 4 doubles, we can load 3 vectors per iteration.
    # Load A[i-1 .. i+2] (4 elements starting at i-1)
    # Load A[i .. i+3] (4 elements starting at i)
    # Load A[i+1 .. i+4] (4 elements starting at i+1)
    # This is 3 loads per 4 elements. 0.75 loads/element. Good.
    
    # Let's do this:
    # rdi = &A[1]
    # Loop while rdi < r10 (end of vector region)
    
    movq %r8, %rdi                 # rdi = &A[1] (current i)
    movq %r9, %rsi                 # rsi = &B[1] (current i)
    
.L_vec_loop_B:
    # Load A[i-1 .. i+2] -> ymm1
    vmovupd -8(%rdi), %ymm1
    # Load A[i .. i+3] -> ymm2
    vmovupd (%rdi), %ymm2
    # Load A[i+1 .. i+4] -> ymm3
    vmovupd 8(%rdi), %ymm3
    
    # Sum: ymm1 + ymm2 + ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    
    # Divide by 3.0 (multiply by 1/3)
    vmulpd %ymm0, %ymm1, %ymm1
    
    # Store to B[i .. i+3]
    vmovupd %ymm1, (%rsi)
    
    # Advance
    addq $32, %rdi
    addq $32, %rsi
    cmpq %r10, %rdi
    jne .L_vec_loop_B

    # --- Scalar cleanup for B ---
    # r14 = n. Interior indices 1 to n-2.
    # Vector loop processed up to index (n-2) rounded down to multiple of 4.
    # Let's calculate remaining start index.
    # We can just loop from last vector index + 1 to n-2.
    # But easier: loop i from 1 to n-2 scalar if not vectorized.
    # Since we have vector loop, we need scalar tail.
    # rdi now points to A[1 + 4*vec_iters]
    # rsi points to B[1 + 4*vec_iters]
    # Limit is &A[n-1] (since i < n-1, max i is n-2). Address &A[n-1].
    leaq -8(%r12, %r14, 8), %rax   # rax = &A[n-1] (exclusive upper bound for i)
    # Actually i goes up to n-2. Address of A[n-2] is A + (n-2)*8.
    # Loop while rdi < &A[n-1]
    leaq (%r12, %r14, 8), %rax     # rax = &A[n] (one past end)
    subq $16, %rax                 # rax = &A[n-2] + 8? No.
    # i max = n-2. Address = A + (n-2)*8 = A + 8n - 16.
    leaq -16(%r12, %r14, 8), %rax  # rax = &A[n-2] + 8? Wait.
    # A base = r12. A[n] = r12 + 8*n.
    # A[n-2] = r12 + 8*n - 16.
    # We want to process while rdi <= &A[n-2].
    # So condition rdi < &A[n-1] (since &A[n-1] = r12 + 8n - 8).
    leaq -8(%r12, %r14, 8), %rax   # rax = &A[n-1]
    
.L_scalar_tail_B:
    cmpq %rax, %rdi
    jae .L_done_B
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    vmovsd -8(%rdi), %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vaddsd 8(%rdi), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rdi
    addq $8, %rsi
    jmp .L_scalar_tail_B

.L_done_B:
    # --- Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ---
    # Same logic, swap A and B roles.
    # r8 = &A[1], r9 = &B[1], r10 = end of vector region for A (same as B)
    # But note: B was just written. We read B, write A.
    
    movq %r9, %rdi                 # rdi = &B[1] (src)
    movq %r8, %rsi                 # rsi = &A[1] (dst)
    
.L_vec_loop_A:
    vmovupd -8(%rdi), %ymm1
    vmovupd (%rdi), %ymm2
    vmovupd 8(%rdi), %ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq $32, %rdi
    addq $32, %rsi
    cmpq %r10, %rdi
    jne .L_vec_loop_A

    # Scalar tail for A
    leaq -8(%r13, %r14, 8), %rax   # rax = &B[n-1] (bound for src rdi)
    movq %r9, %rdi                 # Reset rdi to &B[1] + vec_offset? No, rdi is already advanced.
    # rdi is currently at end of vector region for B.
    # rsi is at end of vector region for A.
    
.L_scalar_tail_A:
    cmpq %rax, %rdi
    jae .L_done_A
    vmovsd -8(%rdi), %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vaddsd 8(%rdi), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rdi
    addq $8, %rsi
    jmp .L_scalar_tail_A

.L_done_A:
    # Decrement tsteps and loop
    decq %r15
    jnz .L_tstep_loop

    jmp .L_end

.L_scalar_only_setup:
    # n < 6, so n-2 < 4. No vector loop possible.
    # Just run scalar loops for all tsteps.
    movq %r12, %r8                 # r8 = A
    movq %r13, %r9                 # r9 = B
    jmp .L_scalar_tstep_loop

.L_scalar_tstep_loop:
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    leaq 8(%r8), %rdi              # rdi = &A[1]
    leaq 8(%r9), %rsi              # rsi = &B[1]
    leaq -8(%r8, %r14, 8), %rax    # rax = &A[n-1] (limit)
.L_scalar_B_only:
    cmpq %rax, %rdi
    jae .L_scalar_A_only
    vmovsd -8(%rdi), %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vaddsd 8(%rdi), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rdi
    addq $8, %rsi
    jmp .L_scalar_B_only

.L_scalar_A_only:
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    leaq 8(%r9), %rdi              # rdi = &B[1]
    leaq 8(%r8), %rsi              # rsi = &A[1]
    leaq -8(%r9, %r14, 8), %rax    # rax = &B[n-1]
.L_scalar_A_only_loop:
    cmpq %rax, %rdi
    jae .L_scalar_tstep_done
    vmovsd -8(%rdi), %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vaddsd 8(%rdi), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    addq $8, %rdi
    addq $8, %rsi
    jmp .L_scalar_A_only_loop

.L_scalar_tstep_done:
    decq %r15
    jnz .L_scalar_tstep_loop

.L_end:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 32
LC0:
    .long 0x3e2aaaab  # 1.0/3.0 in float (0x3e2aaaab)
    .long 0
    .long 0
    .long 0
    .long 0
    .long 0
    .long 0
    .long 0
.size LC0, 32
