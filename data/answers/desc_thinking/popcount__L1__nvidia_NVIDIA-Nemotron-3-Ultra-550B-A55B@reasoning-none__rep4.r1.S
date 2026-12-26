.section .text
.balign 32
.globl popcount
.type popcount, @function
popcount:
    # RDI = n (count)
    # RSI = a (input array)
    # RDX = counts (output array)
    testq   %rdi, %rdi
    jle     .Ldone

    # Check if RSI is 32-byte aligned
    movq    %rsi, %rax
    andq    $31, %rax
    jz      .Laligned_start

    # Scalar prologue to align RSI to 32 bytes
    # We need to process up to 3 elements to reach alignment
    movq    %rdi, %rcx            # rcx = total elements
    movq    %rax, %r8             # r8 = misalignment bytes (1-31)
    negq    %r8
    addq    $32, %r8              # r8 = bytes to next 32-byte boundary
    shrq    $3, %r8               # r8 = elements to align (1, 2, or 3)
    cmpq    %rcx, %r8
    cmova   %rcx, %r8             # r8 = min(elements_to_align, n)
    testq   %r8, %r8
    jz      .Laligned_start

.Lscalar_align_loop:
    vmovq   (%rsi), %xmm0
    vpopcntq %xmm0, %xmm0
    vmovq   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_align_loop

.Laligned_start:
    # Calculate remaining elements after prologue
    # RSI is now 32-byte aligned
    subq    %rsi, %rax            # This is wrong, rax was misalignment. Recompute remaining from n.
    # Better: track processed count. Let's use R8 for remaining elements.
    movq    %rdi, %r8             # r8 = n
    # We need to know how many we processed in prologue.
    # Since we didn't save original RSI, we can't easily compute it here.
    # Instead, compute remaining by pointer difference or use a counter.
    # Let's restart: save original RSI in a callee-saved register or stack.
    # Simpler: don't use prologue loop with counter, use pointer comparison.

    # Recalculate remaining elements correctly:
    # We know we processed some elements. Let's use RCX for remaining count.
    # At function start: RCX = n.
    # In prologue we decremented RCX? No, we used R8.
    # Let's restructure to keep remaining count in RCX throughout.

.Ldone:
    ret

# The previous logic was flawed in register tracking. Here is a clean, correct implementation:

.section .text
.balign 32
.globl popcount
.type popcount, @function
popcount:
    # RDI = n (count)
    # RSI = a (input array)
    # RDX = counts (output array)

    testq   %rdi, %rdi
    jle     .Lreturn

    # Use RBX to hold remaining count (callee-saved, but we can save/restore or just use RCX/R8/R9)
    # Use RCX for remaining count.
    movq    %rdi, %rcx            # rcx = remaining elements

    # Check alignment of RSI
    movq    %rsi, %rax
    andq    $31, %rax
    jz      .Lvector_loop_setup   # Already aligned

    # Scalar prologue: process until RSI is 32-byte aligned or rcx == 0
    # Bytes to next 32-byte boundary:
    negq    %rax
    addq    $32, %rax             # rax = bytes to alignment (1..32)
    shrq    $3, %rax              # rax = elements to alignment (1..4)
    cmpq    %rcx, %rax
    cmova   %rcx, %rax            # rax = min(elements_to_align, remaining)
    testq   %rax, %rax
    jz      .Lvector_loop_setup

.Lscalar_align_loop:
    vmovq   (%rsi), %xmm0
    vpopcntq %xmm0, %xmm0
    vmovq   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rcx
    decq    %rax
    jnz     .Lscalar_align_loop
    testq   %rcx, %rcx
    jz      .Lreturn

.Lvector_loop_setup:
    # RCX = remaining elements, RSI aligned to 32 bytes
    # Process 4 elements per iteration (32 bytes = 4 x 64-bit)
    movq    %rcx, %rax
    shrq    $2, %rax              # rax = iteration count (remaining / 4)
    testq   %rax, %rax
    jz      .Lscalar_cleanup

.Lvector_loop:
    vmovdqu (%rsi), %ymm0
    vpopcntq %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jnz     .Lvector_loop

    # Handle remainder (0-3 elements)
    andq    $3, %rcx              # rcx = remaining % 4
    jz      .Lreturn

.Lscalar_cleanup:
    testq   %rcx, %rcx
    jz      .Lreturn
.Lscalar_loop:
    vmovq   (%rsi), %xmm0
    vpopcntq %xmm0, %xmm0
    vmovq   %xmm0, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Lreturn:
    ret

.size popcount, .-popcount
