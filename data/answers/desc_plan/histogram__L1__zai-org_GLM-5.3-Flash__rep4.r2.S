# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64: n -> rdi, data -> rsi, nbins -> rdx, hist -> rcx
#
# Implementation:
#   1. zero all nbins counters of hist (rep stosq)
#   2. for each of the n elements: hist[data[i]] += 1
#
# The counting is a plain scalar read-modify-write loop.  Because each
# element does its own memory RMW, duplicate values within any window are
# handled automatically with no duplicate-detection logic, and nothing
# depends on values packing into 32-bit gather indices.  All sizes are
# runtime arguments; n and nbins are >= 1, and every data element is in
# [0, nbins-1], so the computed address rbx + idx*8 is always inside hist.

    .text
    .globl histogram
    .type  histogram, @function
    .align 16
histogram:
    push %rbx
    push %r12
    push %r13

    mov  %rcx, %rbx             # rbx = hist base (callee-saved)
    mov  %rsi, %r12             # r12 = data read pointer (callee-saved)
    lea  (%rsi,%rdi,8), %r13    # r13 = data + n*8, end of the data array
                                # (rdi still holds n here)

# ---------------- Phase A: zero hist (nbins qwords) ----------------
    xor  %eax, %eax
    mov  %rbx, %rdi             # rdi = hist (n no longer needed, saved in r13)
    mov  %rdx, %rcx             # rcx = nbins
    rep  stosq                  # zero nbins longs at hist

# ---------------- Phase B: count ----------------
    cmp  %r13, %r12
    je   .Ldone
.Lloop:
    mov  (%r12), %rax           # idx = data[i]; values are in [0, nbins-1],
                                # so the 64-bit load is a valid index
    addq $1, (%rbx,%rax,8)      # hist[idx] += 1 (memory RMW: duplicates OK)
    add  $8, %r12
    cmp  %r13, %r12
    jne  .Lloop
.Ldone:
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size histogram, .-histogram
