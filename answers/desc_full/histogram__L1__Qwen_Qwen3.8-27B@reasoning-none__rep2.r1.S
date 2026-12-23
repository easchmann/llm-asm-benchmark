    .text
    .globl histogram
    .type histogram, @function

histogram:
    # System V ABI:
    # %rdi = n
    # %rsi = data
    # %rdx = nbins
    # %rcx = hist

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r14 = nbins, r15 = n
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %rsi, %r13   # data pointer
    movq    %rcx, %r12   # hist pointer

    # Zero out hist array: nbins * 8 bytes
    # Use a loop with 64-bit stores
    # r12 = hist pointer, r14 = nbins

    # Let's use a counter approach
    # We'll zero from the end to avoid issues
    # Actually, let's just do a simple forward loop

    # Save r14 (nbins) since we'll modify it in the zero loop
    # Actually, we need nbins for nothing else, but let's preserve it in r14
    # We'll use a temporary counter

    # Use rax as counter for zeroing
    # r12 = hist, r14 = nbins
    # Zero nbins longs

    # We can use a more efficient approach: zero in chunks
    # But let's keep it simple first

    movq    %r14, %rax      # rax = nbins (count of elements to zero)

.L_zero_loop:
    # Zero one element at a time
    # hist[rax] = 0
    # But rax is the counter, and we're using it as the offset index
    # We need a separate counter

    # Let me restructure: use rbx as counter
    # r12 = hist, r14 = nbins
    # rbx = 0 to nbins-1

    # Actually, let me redo this properly
    # We already have rax = nbins, but we'll use it differently

    # Let me restart the zeroing approach:
    # Use a backward loop to avoid the need for a separate end pointer
    # Or just use a simple forward loop with a counter in rbx

    # Restore rax usage: let's use rbx as the loop counter
    movq    $0, %rbx
    movq    %r14, %rax      # rax = nbins (end count)

.L_zero_loop2:
    movq    $0, 8*(%r12, %rbx)
    incq    %rbx
    cmpq    %rax, %rbx
    jb      .L_zero_loop2

    # Now process data array: for each i in [0, n)
    # hist[data[i]]++
    # r13 = data pointer
    # r12 = hist pointer
    # r15 = n (count)

    movq    $0, %rbx        # rbx = i
    movq    %r15, %rax      # rax = n

.L_main_loop:
    # Load data[i]
    movq    8*(%r13, %rbx), %rcx
    # rcx is the bin index, between 0 and nbins-1
    # Increment hist[rcx]
    lock addq $1, 8*(%r12, %rcx)

    incq    %rbx
    cmpq    %rax, %rbx
    jb      .L_main_loop

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

    .size histogram, .-histogram
