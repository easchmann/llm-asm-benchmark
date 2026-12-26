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

    # Compute r = n % 4 and q = n / 4
    movq    %rdi, %rax
    andq    $3, %rax            # %rax = r
    shrq    $2, %rdi            # %rdi = q

    # Set up pointers
    movq    %rsi, %rcx          # %rcx = x pointer
    # %rdx = y pointer (already set)

    # Broadcast 'a' to %ymm1 for the vector loop
    vpbroadcastq %xmm0, %ymm1   # %ymm1 = [a, a, a, a]

    # Vector loop
    cmpq    $0, %rdi
    je      .Lscalar_tail

.Lvector_loop:
    # Load 4 doubles from x
    vmovupd (%rcx), %ymm2       # %ymm2 = x[0..3]

    # Load 4 doubles from y
    vmovupd (%rdx), %ymm3       # %ymm3 = y[0..3]

    # Multiply: %ymm2 = a * x
    vmulpd  %ymm1, %ymm2, %ymm2

    # Add: %ymm3 = y + a*x  ->  %ymm3 = y + %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3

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
    # Zero upper 128 bits of YMM registers since we used AVX
    vzeroupper

    ret
