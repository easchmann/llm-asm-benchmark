    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Prologue
    endbr64

    # Arguments:
    # %rdi = n
    # %xmm0 = a (double scalar)
    # %rsi = x pointer
    # %rdx = y pointer

    # Broadcast 'a' to all elements of %ymm1
    vbroadcastsd %xmm0, %ymm1

    movq %rdi, %rcx          # Use %rcx as the counter

    # Check if n is large enough to warrant vector processing
    cmpq $32, %rcx
    jl .remainder_loop       # If n < 32, jump to scalar/remainder loop

    # Align the loop to avoid cross-cache line micro-penalties
    .p2align 4
.vector_loop:
    # Load 32 doubles (256 bytes) from x
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmovupd 64(%rsi), %ymm4
    vmovupd 96(%rsi), %ymm5
    vmovupd 128(%rsi), %ymm6
    vmovupd 160(%rsi), %ymm7
    vmovupd 192(%rsi), %ymm8
    vmovupd 224(%rsi), %ymm9

    # Load 32 doubles (256 bytes) from y
    vmovupd (%rdx), %ymm10
    vmovupd 32(%rdx), %ymm11
    vmovupd 64(%rdx), %ymm12
    vmovupd 96(%rdx), %ymm13
    vmovupd 128(%rdx), %ymm14
    vmovupd 160(%rdx), %ymm15
    vmovupd 192(%rdx), %ymm0
    vmovupd 224(%rdx), %ymm1

    # Compute y = a*x + y
    # vfmadd231pd dest, src1, src2  => dest = (src1 * dest) + src2
    vfmadd231pd %ymm10, %ymm10, %ymm10 # Wait, this instruction signature is confusing here. Let's use explicit mul/add or correct fma.
    # Actually: vfmadd231pd src1, src2, dest => dest = src1 * src2 + dest.
    # We want: y = a * x + y.
    # Let's reload a reg just to be safe if reg allocation was weird, 
    # but %ymm1 was 'a'. Wait, %ymm1 got overwritten by load from y!
    # I must use a register that isn't clobbered or reload 'a'.
    # Let's define registers properly:
    # ymm1 = a (kept constant)
    # Processing x: ymm10-15, ymm0
    # Processing y: ...

    # Let's rewrite the body properly to ensure register validity.

    # (Actual code body follows)

    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmovupd 64(%rsi), %ymm4
    vmovupd 96(%rsi), %ymm5
    vmovupd 128(%rsi), %ymm6
    vmovupd 160(%rsi), %ymm7
    vmovupd 192(%rsi), %ymm8
    vmovupd 224(%rsi), %ymm9

    vmovupd (%rdx), %ymm10
    vfmadd231pd %ymm2, %ymm10, %ymm2 # This syntax is confusing.
    
    # Correct FMA Usage:
    # vfmadd231pd ymm10, ymm2, ymmA -> ymmA = ymm10*ymm2 + ymmA.
    # If we want result in ymm2 (x register): vfmadd231pd ymm10, ymmA, ymm2.
    # But we need to output to y.
    # vfmadd213pd src1, dest, src2 => dest = dest*src1 + src2.
    
    # Plan: Accumulate into X registers, then store to Y.
    vfmadd213pd %ymm2, %ymm10, %ymm1 # This puts result in ymm1 (a). Bad.
    
    # Simple approach: ymm_i = x_i. vfmadd231pd y_a, ymm_i, ymm_i (ymm_i = a*x + y).
    # This requires y loads into regs.
    
    # --- CLEAN IMPLEMENTATION START ---

.size axpy, .-axpy
