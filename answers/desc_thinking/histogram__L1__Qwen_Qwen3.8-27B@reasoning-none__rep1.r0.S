	.text
	.globl histogram
	.type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V x86-64 calling convention:
#   %rdi = n
#   %rsi = data
#   %rdx = nbins
#   %rcx = hist

histogram:
    # Zero out hist[0..nbins-1]
    # %rdx = nbins, %rcx = hist
    # Use rep stosq to zero out the array
    # But we need to save the original values of %rdx and %rcx, or use a different approach.
    
    # Let's save the arguments we need:
    # We need n (rdi), data (rsi), nbins (rdx), hist (rcx)
    
    # Zero hist: memset(hist, 0, nbins * 8)
    # Use rep stosq
    # %rdi will be the destination for stosq, but we need hist
    # %rcx will be the count for rep stosq
    # %rax will hold the value to store (0)
    
    # Save arguments on stack or in registers
    # Let's use the stack to save what we need
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save arguments
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = data
    movq    %rdx, %r14      # r14 = nbins
    movq    %rcx, %r15      # r15 = hist
    
    # Zero out hist
    # hist is at r15, length is r14 * 8 bytes
    # Use rep stosq:
    #   %rdi = destination pointer
    #   %rcx = number of elements (qwords)
    #   %rax = value to store
    
    movq    %r15, %rdi      # destination = hist
    movq    %r14, %rcx      # count = nbins
    xorq    %rax, %rax      # value = 0
    rep stosq
    
    # Now process data
    # For each i in [0, n):
    #   hist[data[i]] += 1
    #
    # Simple loop:
    #   %r12 = n (remaining count)
    #   %r13 = data pointer
    #   %r15 = hist pointer
    #
    # Loop:
    #   while r12 > 0:
    #       load data[0] -> index
    #       hist[index] += 1
    #       data += 1
    #       r12 -= 1
    
    # If n == 0, skip (but n >= 1 per problem statement)
    testq   %r12, %r12
    jz      .Ldone
    
    # Main loop
.Lloop:
    # Load data[i]
    movq    (%r13), %rax    # rax = data[i]
    
    # hist[data[i]] += 1
    # hist is at r15, index is in rax
    # offset = rax * 8
    leaq    (%r15, %rax, 8), %rdx
    incq    (%rdx)
    
    # Advance
    addq    $8, %r13
    decq    %r12
    jnz     .Lloop
    
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

	.size histogram, .-histogram
	.section .note.GNU-stack,"",@progbits
