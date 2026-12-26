    .globl histogram
histogram:
    # Arguments:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Move arguments to callee-saved registers for safety
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = data
    movq %rdx, %r14          # r14 = nbins
    movq %rcx, %rbx          # rbx = hist

    # --- Phase 1: Zero-fill hist ---
    # rdx = loop counter (nbins)
    movq %r14, %rdx
    movq %rbx, %rdi          # rdi = hist pointer

    # Check if count is small
    cmpq $32, %rdx
    jmp .Lzero_scalar        # If nbins < 32, just do scalar

    # Vector size = 32 bytes (4 longs)
    # Round down nbins to multiple of 32 for optimized block processing
    movq %rdx, %rcx
    andq $-32, %rcx          # rcx = count & ~31
    xorq %rax, %rax

.Lzero_vector_loop:
    # Unroll 8x (256 bytes per iteration)
    vmovdqa %ymm0, (%rdi)
    vmovdqa %ymm0, 32(%rdi)
    vmovdqa %ymm0, 64(%rdi)
    vmovdqa %ymm0, 96(%rdi)
    vmovdqa %ymm0, 128(%rdi)
    vmovdqa %ymm0, 160(%rdi)
    vmovdqa %ymm0, 192(%rdi)
    vmovdqa %ymm0, 224(%rdi)
    addq $256, %rdi
    subq $32, %rdx
    cmpq %rax, %rdx
    jg .Lzero_vector_loop

    # Zero ymm0 after use
    vzeroupper

    # Check for remainder (we zeroed 32 at a time, but nbins might have been e.g. 100)
    # The loop above decrements rdx until <= 0. 
    # Actually, simpler logic: handle bulk, then tail.

    # Let's restructure for clarity and safety.
    # Reset pointers to handle the tail logic correctly.

    # Fast path check
    movq %r14, %rdx          # count
    cmpq $8, %rdx
    jae .Lbulk_zero

.Lzero_scalar:
    testq %rdx, %rdx
    jle .Lphase2
    xorq %rax, %rax
.Lzero_scalar_loop:
    movq $0, (%rdi)
    addq $8, %rdi
    decq %rdx
    jnz .Lzero_scalar_loop
    jmp .Lphase2

.Lbulk_zero:
    vxorps %ymm0, %ymm0, %ymm0
    movq %rdx, %rcx           # Save count
    movq %rcx, %rax
    andq $-8, %rax            # Bulk count (multiple of 8 longs = 64 bytes)

.Lbulk_zero_loop:
    vmovdqu %ymm0, (%rdi)
    vmovdqu %ymm0, 32(%rdi)
    addq $64, %rdi
    subq $8, %rax
    jnz .Lbulk_zero_loop

    vzeroupper

    # Handle remainder
    movq %rcx, %rdx
    andq $7, %rdx             # Remainder
    jnz .Lzero_scalar
    jmp .Lphase2

    # --- Phase 2: Histogram ---
.Lphase2:
    movq %r12, %rdx           # loop count = n
    movq %r13, %rsi           # ptr = data
    movq %rbx, %rcx           # base = hist

    # If n is huge, we could vectorize, but standard loop is often faster 
    # due to the dependency chain. Let's use a tight unrolled scalar loop.

    movq %rdx, %rax
    andq $-2, %rax            # n & ~1 (process 2 at a time)
    jz .Lphase2_single
    subq %rax, %rdx           # remainder count

.Lphase2_double:
    movq (%rsi), %r8
    movq 8(%rsi), %r9
    
    incq (%rcx, %r8, 8)
    incq (%rcx, %r9, 8)

    addq $16, %rsi
    subq $2, %rax
    jnz .Lphase2_double

.Lphase2_single:
    testq %rdx, %rdx
    jle .Lepilogue

.Lphase2_final:
    movq (%rsi), %r8
    incq (%rcx, %r8, 8)
    addq $8, %rsi
    decq %rdx
    jnz .Lphase2_final

.Lepilogue:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
