# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# double nrm2(long n, const double *x)
#
# System V calling convention:
#   arg1 (n) in %rdi
#   arg2 (x) in %rsi
#   return value in %xmm0
#
# We compute sqrt(sum(x[i]^2)) for i = 0..n-1.
# Use SSE2 with loop unrolling for efficiency.
# Handle n=1 specially? No, n >= 1.
#
# Strategy:
#   - If n is small, do it simply.
#   - For general case, use a loop.
#
# Let's use a simple approach:
#   Load x[0], square it, accumulate.
#   Loop over remaining elements.
#
# But for better performance, we can unroll by 4 using SSE2.
#
# Let's write a clean implementation:
#
#   %rdi = n
#   %rsi = x pointer
#
# We'll use:
#   %rdi for n (original)
#   %rcx as counter or remaining count
#   %rdx as loop index or offset
#   %xmm1 as accumulator
#
# Approach:
#   - Set up accumulator %xmm1 to 0
#   - Loop while n > 0:
#       load x[i], multiply by itself, add to accumulator
#       increment i, decrement n
#   - sqrt the accumulator
#
# But this is a simple scalar loop. Let's use SSE2 for some speedup.
# Actually, let's just do a clean scalar loop with SSE2 for the multiply and add.
#
# Wait, we can do better. Let's unroll by 4.
#
# Here's the plan:
#   1. Handle the case where n < 4 with a simple loop.
#   2. For n >= 4, process in chunks of 4 using SSE2.
#
# Actually, let's keep it simple and correct. A scalar loop with SSE2 instructions
# for multiply and add is fine. Let's just do that.
#
# Simpler: just loop, load, mul, addps (or mulsd/addsd), until done.
#
# Let me write a straightforward version:

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Save registers we'll clobber
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    
    # %rdi = n, %rsi = x
    movq    %rdi, %rbx        # save n in rbx
    xorps   %xmm0, %xmm0      # accumulator = 0.0
    
    # If n == 0, return 0. But problem says n >= 1.
    # Let's handle n >= 1.
    
    # We'll use a simple loop.
    # %rbx = remaining count
    # %rsi = current pointer
    
    # For better performance, let's unroll by 4.
    # First, handle the tail where n < 4.
    
    # Actually, let me just do a simple loop for clarity and correctness.
    
    testq   %rbx, %rbx
    jle     .Ldone            # if n <= 0, skip (shouldn't happen per spec)
    
.Lloop:
    movsd   (%rsi), %xmm1     # load x[i]
    mulpd   %xmm1, %xmm1      # xmm1 = x[i] * x[i]
    addsd   %xmm1, %xmm0      # accumulator += x[i]^2
    addq    $8, %rsi          # x += 8 (next double)
    decq    %rbx              # n--
    jnz     .Lloop
    
.Ldone:
    sqrtsd  %xmm0, %xmm0      # sqrt(accumulator)
    
    # Restore registers
    popq    %r13
    popq    %r12
    popq    %rbx
    
    ret
    
    .size nrm2, .-nrm2
