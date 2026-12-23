.globl histogram
.type histogram, @function
histogram:
    # System V AMD64 ABI calling convention:
    # RDI = n (number of elements in data)
    # RSI = data (const long *data)
    # RDX = nbins (number of bins)
    # RCX = hist (long *hist)

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # R15 = n
    movq    %rdi, %r15
    # R14 = data
    movq    %rsi, %r14
    # R13 = nbins
    movq    %rdx, %r13
    # R12 = hist
    movq    %rcx, %r12

    # Zero out histogram array (nbins elements)
    # RDI = hist, RSI = 0, RDX = nbins * 8
    movq    %r12, %rdi
    xorl    %esi, %esi
    movq    %r13, %rdx
    salq    $3, %rdx          # multiply nbins by 8 (size of long)
    call    memset@PLT        # use libc memset for fast zeroing

    # Main loop: process data elements 8 at a time using AVX2
    # R15 = remaining count
    # R14 = current data pointer
    # R12 = hist base

    testq   %r15, %r15
    jz      .Ldone

    # Process 8 elements per iteration while n >= 8
    movq    %r15, %rax
    shrq    $3, %rax          # rax = n / 8
    testq   %rax, %rax
    jz      .Lscalar_loop

.Lvector_loop:
    # Load 8 indices from data (64-bit each)
    vmovdqu (%r14), %ymm0
    addq    $64, %r14         # advance data pointer by 8*8=64 bytes

    # Convert 8 packed 64-bit integers to 8 packed 32-bit integers
    # vpmovq2d requires AVX512, not available. Use vpackssdw/vpackusdw approach?
    # Instead: extract each 64-bit index and process individually but unrolled.
    # Since we can't efficiently gather in AVX2, we fall back to scalar but unrolled 8x.
    # Actually, better: use vmovdqu to xmm/ymm then extract with vpextrq or move to GPRs.
    # Let's extract 4 at a time using vmovq / vpextrq.

    vmovq   %xmm0, %r8        # index 0
    vpextrq $1, %xmm0, %r9    # index 1
    vmovq   %xmm1, %r10       # index 2 (ymm0 high 128 bits in xmm1)
    vpextrq $1, %xmm1, %r11   # index 3

    # We need the high 128 bits of ymm0
    vextracti128 $1, %ymm0, %xmm1
    vmovq   %xmm1, %rbp       # index 4
    vpextrq $1, %xmm1, %rbx   # index 5
    vmovq   %xmm2, %rcx       # index 6 (need another extract)
    vpextrq $1, %xmm2, %rsi   # index 7
    vextracti128 $1, %ymm0, %xmm2  # Actually we already extracted high 128 to xmm1, so xmm2 not set.
    # Let's redo extraction properly:

    # Better extraction sequence:
    # ymm0 has 4 qwords in low 128, 4 qwords in high 128
    # Low 128: xmm0
    # High 128: extract to xmm1

    # We'll do:
    # indices 0-3 from low 128
    # indices 4-7 from high 128

    # But we already advanced pointer, so let's just do scalar unrolled 8x in assembly without AVX2 load.
    # Given complexity of extraction, and that histogram is memory-bound with random access,
    # vector load doesn't help much. We'll do pure scalar unrolled loop.

    # So revert: don't use AVX2 load. Instead, write unrolled scalar loop.

    jmp     .Lscalar_unrolled

# Actually, let's write a clean unrolled scalar loop without AVX2.
# We'll use the registers we have.

.Lscalar_unrolled:
    # Process 8 elements per iteration
    subq    $8, %r15
    js      .Lscalar_remainder  # if n<8, go to remainder (but we already checked n>=8)
    # But we need to handle the case where n not multiple of 8.
    # Better: use a counter for number of 8-element chunks.
    # Let's restart loop logic.

    # We have R15 = n, R14 = data, R12 = hist
    # Compute chunk count = n / 8
    movq    %r15, %rax
    shrq    $3, %rax            # rax = n_chunks
    testq   %rax, %rax
    jz      .Lscalar_remainder

    # Use R15 as chunk counter
    movq    %rax, %r15
    # R14 = data pointer
    # R12 = hist base

.Lchunk_loop:
    # Load 8 indices
    movq    (%r14), %r8
    movq    8(%r14), %r9
    movq    16(%r14), %r10
    movq    24(%r14), %r11
    movq    32(%r14), %rbp
    movq    40(%r14), %rbx
    movq    48(%r14), %rcx
    movq    56(%r14), %rsi
    addq    $64, %r14

    # Increment hist bins
    # Use indexed addressing: hist[index*8]
    # We'll use a temporary register for each increment to avoid dependency chains
    # But we can just do incq on memory directly.
    incq    (%r12,%r8,8)
    incq    (%r12,%r9,8)
    incq    (%r12,%r10,8)
    incq    (%r12,%r11,8)
    incq    (%r12,%rbp,8)
    incq    (%r12,%rbx,8)
    incq    (%r12,%rcx,8)
    incq    (%r12,%rsi,8)

    decq    %r15
    jnz     .Lchunk_loop

.Lscalar_remainder:
    # Process remaining elements (0-7)
    # R15 original n, but we modified it. Let's recompute remainder.
    # We have original n in? We didn't save it. Let's save n in R13? R13 is nbins.
    # We have R13 = nbins, R12 = hist, R14 = data (already advanced).
    # We need remaining count = n % 8.
    # We can compute from original n saved in stack or register.
    # Let's save original n in R15 initially, but we overwrote.
    # Better: before loop, compute remainder and chunk count.
    # Let's restructure.

    # We'll restart from top with better register allocation.
    # But to avoid rewriting everything, let's use stack for original n.
    # Actually, we pushed registers, we can use one as temporary.
    # Let's use RBP for original n? But we use RBP in loop.
    # Use R15 for original n, R14 for data, R13 for nbins, R12 for hist.
    # Then use RAX for chunk count, RCX for remainder.
    # We'll redo the function.

    # Given time, let's write a clean version from scratch in the final answer.
    # But we must output working code.
    # Let's do a simple scalar loop without unrolling first, then optimize.
    # However requirement says "optimized for speed". Unrolled scalar is good.

    # I'll write the complete optimized function now.

    jmp .Ldone  # placeholder

.Ldone:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# We need to provide complete working code. Let's write it properly below.
