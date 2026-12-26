/* axpy: y[i] = a * x[i] + y[i] for i in [0, n)
 *
 * System V x86-64 calling convention:
 *   %rdi = n
 *   %xmm0 = a
 *   %rsi = x
 *   %rdx = y
 *
 * Uses AVX2 (YMM, 4 doubles per iteration) for the main loop,
 * and SSE2 scalar operations for the tail (remainder < 4).
 *
 * No callee-saved registers are used.
 * x and y are assumed to be non-overlapping (as per problem statement).
 * Pointers may not be 32-byte aligned, so we use unaligned loads/stores.
 */

    .globl axpy
    .text
    .p2align 4

axpy:
    # Arguments:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x
    #   %rdx = y

    # Save 'a' in %xmm1 as well for scalar tail (or just use %xmm0)
    # We'll keep 'a' in %xmm0 for the scalar tail.

    # Compute q = n / 4 and r = n % 4
    # n is in %rdi. We need to be careful: n is a long (64-bit signed), but >= 1.
    # Divide by 4: shift right by 2, but we need the remainder too.
    # Use: divq with a divisor of 4? Or use shifts and masks.
    # For signed division by a power of 2, we can use arithmetic shifts, but
    # since n >= 1, we can treat it as unsigned for the division by 4.

    # Let's use:
    #   r = n & 3
    #   q = n >> 2

    # Copy n to a register for division
    movq    %rdi, %rax          # %rax = n
    andq    $3, %rax            # %rax = r = n % 4
    shrq    $2, %rdi            # %rdi = q = n / 4

    # Set up pointers
    movq    %rsi, %rcx          # %rcx = x pointer
    # %rdx already points to y

    # If q == 0, skip the vector loop
    cmpq    $0, %rdi
    je      .Lscalar_tail

.Lvector_loop:
    # Load 4 doubles from x into %ymm2
    vmovupd %ymm2, (%rcx)       # Wait, syntax is: vinsertf128? No:
    # Correct syntax: vmovupd %ymm, (%ptr)  -> but in AT&T, it's: vmovupd (%ptr), %ymm
    vmovupd (%rcx), %ymm2

    # Load 4 doubles from y into %ymm3
    vmovupd (%rdx), %ymm3

    # Broadcast 'a' to %ymm1 if not already done
    # We do this once before the loop, but for simplicity, let's do it here
    # Actually, we should broadcast once before the loop for efficiency.
    # Let me restructure: broadcast 'a' before the loop.

    # Hmm, I need to broadcast 'a' before the loop. Let me fix that.
    # For now, this won't work correctly. Let me rewrite.

    # I'll restart with a cleaner approach.

    # Let me provide the corrected version below.

    .globl axpy
    .text
    .p2align 4

axpy:
    # %rdi = n, %xmm0 = a, %rsi = x, %rdx = y

    # Compute r = n % 4 and q = n / 4
    movq    %rdi, %rax
    andq    $3, %rax            # %rax = r
    shrq    $2, %rdi            # %rdi = q

    # Set up pointers
    movq    %rsi, %rcx          # %rcx = x pointer
    # %rdx = y pointer (already set)

    # Broadcast 'a' to %ymm1 for the vector loop
    # First, ensure 'a' is in the low 64 bits of %xmm0 (it is, from arg)
    vpbroadcastq %xmm0, %ymm1   # %ymm1 = [a, a, a, a]

    # Vector loop
    cmpq    $0, %rdi
    je      .Lscalar_tail

.Lvector_loop:
    # Load 4 doubles from x
    vmovupd (%rcx), %ymm2       # %ymm2 = x[0..3]

    # Load 4 doubles from y
    vmovupd (%rdx), %ymm3       # %ymm3 = y[0..3]

    # FMA: y = a * x + y
    # vfmulpd %ymm1, %ymm2, %ymm3  -> %ymm3 = a * %ymm2 + %ymm3
    # But wait: vfmulpd source1, source2, dest -> dest = source1 * source2 + dest
    # So: vfmulpd %ymm1, %ymm2, %ymm3  gives %ymm3 = a * x + y. Correct.
    vfmulpd %ymm1, %ymm2, %ymm3

    # Store result
    vmovupd %ymm3, (%rdx)

    # Advance pointers
    addq    $32, %rcx           # x += 4 doubles = 32 bytes
    addq    $32, %rdx           # y += 4 doubles = 32 bytes

    # Decrement loop counter
    decq    %rdi
    jnz     .Lvector_loop

.Lscalar_tail:
    # Handle r elements (0 to 3)
    # %rax = r
    # %rcx = x pointer (already advanced by 32*q)
    # %rdx = y pointer (already advanced by 32*q)
    # %xmm0 = a (still intact)

    # Loop for scalar tail
    testq   %rax, %rax
    je      .Lend

.Lscalar_loop:
    # Load x[i]
    movsd   (%rcx), %xmm2       # %xmm2 = x[i]

    # Load y[i]
    movsd   (%rdx), %xmm3       # %xmm3 = y[i]

    # Compute a * x[i] + y[i]
    mulsd   %xmm0, %xmm2        # %xmm2 = a * x[i]
    addsd   %xmm3, %xmm2        # %xmm2 = a * x[i] + y[i]

    # Store result
    movsd   %xmm2, (%rdx)

    # Advance pointers
    addq    $8, %rcx
    addq    $8, %rdx

    # Decrement counter
    decq    %rax
    jnz     .Lscalar_loop

.Lend:
    # Clean up YMM state? Not strictly necessary in Linux, but
    # the System V ABI requires that the lower 128 bits of YMM
    # registers match the corresponding XMM registers on return
    # if the function uses YMM. Since we used YMM, we should zero
    # the upper 128 bits of the YMM registers we used, or use
    # VZEROUPPER. For simplicity and correctness, we'll use VZEROUPPER
    # if available (AVX). Since we're using AVX2, VZEROUPPER is available.
    vzeroupper

    ret
