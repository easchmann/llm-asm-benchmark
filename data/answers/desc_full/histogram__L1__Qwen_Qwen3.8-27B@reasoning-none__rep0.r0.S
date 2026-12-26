    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Parameters (System V AMD64 ABI):
    # %rdi = n
    # %rsi = data
    # %rdx = nbins
    # %rcx = hist

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Initialize hist to 0
    # hist has nbins elements, each 8 bytes
    # Use movdqu with zeroed YMM registers to zero out the array
    # We'll zero in chunks of 32 bytes (4 longs) at a time
    movq    %rdx, %r12      # r12 = nbins (loop counter)
    movq    %rcx, %r13      # r13 = hist pointer
    xorps   %xmm0, %xmm0    # zero
    # We can use movdqu to store 16 bytes at a time, or use rep stosq
    # Let's use a loop with movq for simplicity and correctness
    # Actually, let's use rep stosq which is efficient
    # First zero out the entire hist array
    movq    %r13, %rdi      # rdi = destination (hist)
    movq    %r12, %rcx      # rcx = count (nbins)
    xorl    %eax, %eax      # al = 0 (value to store)
    rep stosq
    # Now %rdi points to hist + nbins*8, %rcx = 0

    # Now process data
    # Load n into a counter
    movq    %rdi, %r14      # r14 = n
    movq    %rsi, %r15      # r15 = data pointer
    # hist pointer again
    # We already have r13 = hist from before, but let me reload to be safe
    # Actually r13 still holds hist. Good.
    xorl    %r14d, %r14d    # loop counter i = 0
    # But wait, I clobbered r14. Let me redo this more carefully.

    # Let me restart the processing section more cleanly:
    # At this point:
    # r12 = nbins
    # r13 = hist
    # r14 was overwritten. Let me use different registers.

    # Actually, let me restructure. I'll save the original args first.

    # Redo:
    # The rep stosq has completed. hist is zeroed.
    # Now:
    # original n is in... hmm, I used %rdi for rep stosq which clobbered it.
    # Let me save all args at the start.

    # Actually I already pushed rbx, r12-r15. Let me just reload from saved values.
    # But I don't have the originals saved properly. Let me redo the whole thing.

    # OK let me write this more carefully.
    # For now, this block is wrong. Let me provide a corrected version below.

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

# Let me rewrite properly:

    .globl histogram
    .type histogram, @function

histogram:
    # %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = data
    movq    %rdx, %r14      # r14 = nbins
    movq    %rcx, %r15      # r15 = hist

    # Zero out hist: nbins * 8 bytes
    # Use rep stosq
    movq    %r15, %rdi      # dest = hist
    movq    %r14, %rcx      # count = nbins
    xorl    %eax, %eax      # 0
    rep stosq

    # Process data
    xorq    %rbx, %rbx      # rbx = i = 0
.Lloop:
    cmpq    %r12, %rbx      # i >= n?
    jge     .Ldone
    movq    (%r13, %rbx, 8), %rax   # data[i]
    leaq    (%r15, %rax, 8), %rcx   # &hist[data[i]]
    lock incq (%rcx)              # hist[data[i]] += 1
    incq    %rbx
    jmp     .Lloop
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size histogram, .-histogram
