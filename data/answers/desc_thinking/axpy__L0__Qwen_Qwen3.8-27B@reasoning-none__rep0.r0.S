# axpy: y[i] = a * x[i] + y[i] for i in 0..n-1
# void axpy(long n, double a, const double *x, double *y)
#
# System V ABI:
#   %rdi = n
#   %xmm0 = a
#   %rsi = x
#   %rdx = y

    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Save callee-saved registers we might clobber: %rbx, %r12, %r13, %r14, %r15
    # We'll use:
    #   %rdi = n (count remaining)
    #   %xmm0 = a (multiplier)
    #   %rsi = x pointer
    #   %rdx = y pointer
    #   %rax = temp for loop counters / addressing
    #   %rbx = save original n or used for loop
    #   %r12, %r13, %r14, %r15 for other temporaries

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Check if n == 0
    testq   %rdi, %rdi
    je      .Ldone

    # Move a into xmm1 as well? No, we need to broadcast a.
    # Let's keep a in xmm0.

    # We'll process in chunks. Let's do 8 doubles at a time with AVX2 (ymm registers, 256 bits = 8 doubles).
    # Or 4 doubles at a time with AVX (xmm, 128 bits = 2 doubles, or ymm = 4 doubles).
    # Actually, ymm holds 4 doubles (256/64 = 4). Wait, 256 bits / 64 bits per double = 4 doubles.
    # So AVX (ymm) processes 4 doubles per iteration.
    # AVX2 doesn't add more vector width for doubles, it adds more integer ops.
    # For doubles, we're limited to 256-bit vectors (4 doubles) without AVX-512.

    # Let's use AVX with ymm registers for 4 doubles at a time.
    # We need to broadcast 'a' into a ymm register.

    # First, let's handle the tail (n % 4) to make n divisible by 4.
    # Actually, it's easier to:
    # 1. Process the tail first (up to 3 elements) using scalar or partial vector.
    # 2. Then process the remaining n/4 * 4 elements in a vectorized loop.

    # Save n for later
    movq    %rdi, %r12      # r12 = n

    # Handle tail: process (n % 4) elements from the beginning? 
    # Or from the end? Let's process from the end to keep x and y pointers aligned for the main loop.
    # Actually, let's process the head: do (n mod 4) elements scalarly, then the rest in vectors.

    # Let rem = n % 4
    movq    %rdi, %rax
    andq    $3, %rax        # rax = n % 4

    # Process rax elements scalarly
    .Lscalar_loop:
    testq   %rax, %rax
    je      .Lvector_start
    vmulsd  (%rsi), %xmm0, %xmm2    # xmm2 = a * x[0]
    vaddsd  (%rdx), %xmm2, %xmm2    # xmm2 = a * x[0] + y[0]
    movsd   %xmm2, (%rdx)           # y[0] = ...
    addq    $8, %rsi                 # x += 8
    addq    $8, %rdx                 # y += 8
    decq    %rax
    jmp     .Lscalar_loop

.Lvector_start:
    # Now r12 - 4*iter elements remain, divisible by 4.
    # Actually, the remaining count is n - (n%4). Let's recompute.
    # The number of 4-element chunks = (n - (n%4)) / 4
    # We can just use the original n and divide.

    # Let's compute the number of 4-element iterations
    movq    %r12, %rax
    andq    $-4, %rax         # rax = n rounded down to multiple of 4
    shrq    $2, %rax          # rax = number of 4-element chunks

    testq   %rax, %rax
    je      .Ldone

    # Broadcast 'a' into a ymm register
    # a is in xmm0. We need to broadcast to all 4 lanes of ymm.
    # vmovddup or vbroadcastsd
    vbroadcastsd (%rdi), %ymm0  # Wait, a is in xmm0, not in memory.
    # We need to either store a to memory or use a different method.
    # Let's use vmovddup which duplicates the lower 64 bits of an xmm into all lanes? 
    # No, vmovddup duplicates the upper 32 bits to both 64-bit halves of xmm, and to all 4 halves of ymm?
    # Actually, for doubles, we can use:
    #   vpermilpd with a specific pattern, or
    #   Store a to a temporary memory location and use vbroadcastsd.
    # Simpler: use vmovq to move to a general register? No.
    
    # Let me just store 'a' to a stack location and broadcast from there.
    subq    $32, %rsp          # align and space for temp
    movsd   %xmm0, (%rsp)     # store a to stack
    vbroadcastsd (%rsp), %ymm0 # ymm0 = a in all 4 lanes

    .Lvector_loop:
    # Load 4 doubles from x: vloadupd ymm1, (rsi)
    vloadupd  %ymm1, (%rsi)   # ymm1 = x[0..3]
    # Load 4 doubles from y: vloadupd ymm2, (rdx)
    vloadupd  %ymm2, (%rdx)   # ymm2 = y[0..3]
    # ymm3 = a * x[0..3]
    vmulpd    %ymm0, %ymm1, %ymm3   # ymm3 = ymm0 * ymm1
    # ymm3 = ymm3 + ymm2
    vaddpd    %ymm2, %ymm3, %ymm3   # ymm3 = ymm3 + ymm2
    # Store back to y
    vstoreupd (%rdx), %ymm3
    # Advance pointers
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jnz     .Lvector_loop

    addq    $32, %rsp
    vmovapd %ymm0, %ymm0    # NOP to ensure ymm0 is zeroed? Not necessary.
    vzeroupper
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",%progbits
