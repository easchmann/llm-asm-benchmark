    .text
    .globl popcount
    .type popcount, @function

popcount:
    # void popcount(long n, const unsigned long *a, long *counts)
    # rdi = n
    # rsi = a
    # rdx = counts

    testq %rdi, %rdi
    jle .Ldone

    # We'll process the array. Use the POPCNT instruction if available,
    # or use a loop with v &= v-1 and increment.
    # Since we can use SSE2/AVX/AVX2, let's use POPCNT for each element.
    # But first, check if POPCNT is available. Actually, on modern x86-64 Linux,
    # we can just use POPCNT. Let's assume it's available since the problem
    # allows AVX2 which implies a relatively modern CPU.
    
    # Actually, to be safe and since the original algorithm uses the clear-bit
    # trick, but POPCNT is a single instruction, let's use POPCNT.
    # However, we should check if we can use POPCNT. On x86-64 with AVX2,
    # POPCNT is typically available (SSE4.2 or later, or specifically POPCNT).
    
    # Let's use a simple loop with POPCNT instruction.
    
    movq %rdi, %rcx      # rcx = loop counter (i)
    xorq %rax, %rax      # rax = 0, will be used as index or counter

.Lloop:
    # Load a[i]
    movq (%rsi, %rcx, 8), %rax
    
    # Count bits using POPCNT
    popcntq %rax, %rax
    
    # Store to counts[i]
    movq %rax, (%rdx, %rcx, 8)
    
    # Increment i
    incq %rcx
    
    # Loop if i < n
    cmpq %rcx, %rdi
    jl .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
