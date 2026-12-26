# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 calling convention:
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
#
# Counts occurrences of each value in data (guaranteed 0..nbins-1)
# and stores hist[b] = number of elements equal to b.

    .text
    .globl histogram
    .type  histogram, @function

histogram:
    # --- Save callee-saved registers ---
    pushq %rbx
    pushq %r12
    pushq %r13

    # --- Stash arguments ---
    movq %rdi, %r13          # r13 = n
    movq %rcx, %rbx          # rbx = hist

    # --- Zero hist[0 .. nbins-1] ---
    # rep stosq: rdi = dest (rdi = hist, 8 bytes per stos), rcx = count, rax = fill value.
    # Data pointer rsi is untouched by stos.
    movq %rdx, %rcx          # rcx = nbins (number of 8-byte entries)
    movq %rbx, %rdi          # rdi = hist
    xorl %eax, %eax          # fill value = 0
    rep stosq                # hist is now all zeros
    # After stosq, rdi = hist + 8*nbins (not needed anymore).

    # --- Compute end pointer of data ---
    leaq (%rsi,%r13,8), %r13 # r13 = data + n (one past the last element)

    # --- Counting loop ---
    # For each element v in data:
    #   hist[v] += 1
    # Values are guaranteed within [0, nbins-1], so no bounds check is needed.
    # (r12 is a scratch register; rsi walks the data array.)
.Lcount_loop:
    movq (%rsi), %r12        # r12 = data[i]
    incq (%rbx,%r12,8)       # hist[v]++  (byte offset v*8 via scale factor)
    addq $8, %rsi            # advance to next element
    cmpq %r13, %rsi
    jne .Lcount_loop

    # --- Restore and return ---
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
