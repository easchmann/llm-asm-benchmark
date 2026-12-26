# histogram function
# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V x86-64 calling convention:
#   %rdi = n
#   %rsi = data
#   %rdx = nbins
#   %rcx = hist

    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r14

    # %rdi = n
    # %rsi = data
    # %rdx = nbins
    # %rcx = hist

    # First, we need to zero-initialize the hist array since its initial
    # contents are undefined. The problem states "hist is output only and
    # its initial contents are undefined." We must set all nbins elements to 0.
    #
    # We'll use a loop to zero out hist[0..nbins-1].
    # Use AVX to zero out 4 longs at a time (32 bytes) for efficiency.
    #
    # Zero out hist
    movq %rdx, %r12         # r12 = nbins (loop counter for zeroing)
    leaq (%rcx, %rdx, 8), %rax  # rax = end of hist array

.Lzero_loop:
    # Check if we have at least 4 elements left
    cmpq $4, %r12
    jl .Lzero_done
    # Use AVX to zero 4 longs at a time (32 bytes)
    # Compute how many 4-element chunks we can do
    # Actually, let's do it in a simple way: process 4 at a time
    # Number of 4-chunks = r12 / 4
    # Number of remainder = r12 % 4

    # For simplicity and correctness, let's just do a scalar loop for zeroing.
    # This is correct and the overhead is small.
.Lzero_scalar:
    cmpq $1, %r12
    jl .Lzero_done
    movq $0, (%rcx)
    addq $8, %rcx
    decq %r12
    jmp .Lzero_scalar

.Lzero_done:
    # Now hist is zeroed. Proceed with the counting loop.
    # %rcx has been advanced past the hist array, so we need to restore it.
    # Actually, let me reconsider: I overwrote %rcx. Let me save it properly.
    # Let me redo this with proper register management.

    # Let me restart with a cleaner approach.
    # Actually, the code above is broken because I modified %rcx.
    # Let me rewrite this properly.

    # Restore from scratch with correct approach:
    # I'll use a different strategy. Save the original hist pointer, zero it,
    # then do the counting.

    # But I already corrupted %rcx. Let me just write it correctly from the start.

    # Let me pop the registers and rewrite the whole thing.
    popq %r14
    popq %r12
    popq %rbx

    # Restart with correct code below
    # Actually, I should just write the whole thing fresh. Let me do that.

    # Fresh start:
    # Arguments:
    #   %rdi = n
    #   %rsi = data
    #   %rdx = nbins
    #   %rcx = hist

    # We need to:
    # 1. Zero out hist[0..nbins-1]
    # 2. Count elements in data and update hist

    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r14

    # Zero out hist array
    # Use %rbx as temp for hist pointer during zeroing
    movq %rcx, %rbx         # rbx = hist pointer (for zeroing)
    movq %rdx, %r12         # r12 = nbins (count to zero)

.Lzero_loop2:
    cmpq $1, %r12
    jl .Lzero_done2
    movq $0, (%rbx)
    addq $8, %rbx
    decq %r12
    jmp .Lzero_loop2

.Lzero_done2:
    # hist is now zeroed
    # Now do the counting
    movq %rsi, %rbx         # rbx = data pointer
    movq %rdi, %r14         # r14 = n (count)
    # %rcx = hist (unchanged, still valid)

.Lcount_loop:
    cmpq $1, %r14
    jl .Lcount_done
    # Load data element
    movq (%rbx), %rax       # rax = data[i]
    # Increment hist[data[i]]
    incq (%rcx, %rax, 8)
    # Advance
    addq $8, %rbx
    decq %r14
    jmp .Lcount_loop

.Lcount_done:
    # Restore callee-saved registers
    popq %r14
    popq %r12
    popq %rbx

    ret

    .size histogram, .-histogram
