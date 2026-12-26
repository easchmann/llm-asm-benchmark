# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# void axpy(long n, double a, const double *x, double *y)
#
# Arguments (System V ABI):
#   %rdi: n
#   %rsi: x pointer
#   %rdx: y pointer
#   %xmm0: a (scalar double)
#
# We use AVX2 (256-bit vectors) for the main loop, processing 4 doubles at a time.
# Tail loop handles remaining 1-3 elements with scalar operations.

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Save nothing - we only use caller-saved registers
    # %rdi = n, %rsi = x, %rdx = y, %xmm0 = a

    # Broadcast scalar a to vector register %ymm2
    # We need to be careful: %xmm0 holds 'a'. We'll use %ymm2 for vector a.
    # First, load a into %ymm2 (upper 128 bits zeroed, but broadcastsd fills all lanes)
    vbroadcastsd %xmm0, %ymm2

    # Set up loop counter
    xorq    %rax, %rax        # rax = 0 (index i)

    # Main vector loop: process 4 doubles at a time
    # Condition: while (i + 4 <= n), i.e., n - i >= 4
.Lvector_loop:
    # Check if we can process another vector of 4
    cmpq    $4, %rdi
    jl      .Ltail_start      # If n < 4, go to tail
    # Actually, we need to check remaining count. Let's restructure.
    # Better approach: use a loop that checks if remaining >= 4
    # Let's use: cmpq $4, %rdi; jl .Ltail_start
    # But we already have %rax as index. Let's just check if n - rax >= 4
    # Simpler: decrement n as we go, or use rax vs original n
    # Let's use a different approach:
    # Save original n in %rcx? No, we want to minimize register usage.
    # Let's use: while (%rdi >= 4) { process 4; %rdi -= 4; pointers += 32 }
    # This modifies %rdi, which is fine since it's caller-saved.

    # Load vector from x and y
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1

    # Multiply x by a, add y, store to y
    vfmulpd %ymm2, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)

    # Update pointers and counters
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi

    # Loop back
    cmpq    $4, %rdi
    jge     .Lvector_loop

    # Tail loop: process remaining 1-3 elements
.Ltail_start:
    # %rdi now holds the number of remaining elements (1, 2, or 3)
    # If %rdi == 0, we're done
    je      .Ldone

    # Process each remaining element
.Ltail_loop:
    # Load x[i] into %xmm1, y[i] into %xmm3
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm3

    # y[i] = a * x[i] + y[i]
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    movsd   %xmm1, (%rdx)

    # Update pointers and counter
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail_loop

.Ldone:
    # Clean up XMM state if needed? Not strictly necessary for caller-saved
    # but good practice. Since we don't use VEX.256 encoding that affects
    # upper bits of YMM registers in a problematic way for this simple case,
    # and we're not using masked operations, we should be fine.
    # Actually, to be safe and avoid leaving upper 128 bits of YMM0/1 in
    # an undefined state that might confuse other code, we could zero them,
    # but since all registers we used are caller-saved, it's not strictly
    # required. However, let's be clean.
    # We don't need to explicitly clear since we're returning and these are
    # caller-saved.

    ret
    .size axpy, .-axpy
