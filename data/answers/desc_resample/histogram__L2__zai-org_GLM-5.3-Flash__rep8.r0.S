# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 ABI:
#   rdi = n        (number of data elements, >= 1)
#   rsi = data     (pointer to n longs, each value in [0, nbins-1])
#   rdx = nbins    (number of bins, >= 1)
#   rcx = hist     (pointer to nbins longs, output only, undefined contents)
#
# Computes hist[b] = |{ i : data[i] == b }| for 0 <= b < nbins.

    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12                  # r12 = n
    mov %rsi, %r13                  # r13 = data
    mov %rdx, %r14                  # r14 = nbins
    mov %rcx, %r15                  # r15 = hist

    # -----------------------------------------------------------------
    # Zero the histogram: nbins quadwords.
    # -----------------------------------------------------------------
    mov %r15, %rdi                  # destination = hist
    mov %r14, %rcx                  # count = nbins
    xor %eax, %eax                  # value to store = 0
    rep stosq                       # hist[0 .. nbins-1] = 0

    # -----------------------------------------------------------------
    # Main counting loop, exploiting runs of equal consecutive values
    # (a very common pattern in data destined for histograms).
    #
    #   rbx = value of the current run (previous data element)
    #   r8  = pending count for the current run
    #   r9  = loop index i
    #
    # The pending count is flushed into hist[rbx] whenever the value
    # changes, and once more after the loop ends.
    # -----------------------------------------------------------------
    mov $-1, %rbx                   # previous value: -1 (data values are >= 0,
                                    # so the first element starts a new run)
    xor %r8d, %r8d                  # pending count = 0
    xor %r9d, %r9d                  # i = 0

.Lloop:
    mov (%r13,%r9,8), %rax          # rax = data[i]
    cmp %rbx, %rax
    je .Lsame                       # same as previous element -> extend run

    # Value changed: flush pending count into hist[prev].
    test %r8, %r8
    jz .Lnewrun                     # nothing pending yet (first element)
    add %r8, (%r15,%rbx,8)          # hist[prev] += pending

.Lnewrun:
    mov %rax, %rbx                  # prev = data[i]
    mov $1, %r8                     # pending = 1
    jmp .Lnext

.Lsame:
    inc %r8                         # pending++

.Lnext:
    inc %r9
    cmp %r12, %r9
    jl .Lloop                       # while (i < n)

    # Flush the final run (always non-empty, since n >= 1).
    add %r8, (%r15,%rbx,8)          # hist[prev] += pending

    # -----------------------------------------------------------------
    # Epilogue
    # -----------------------------------------------------------------
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size histogram, .-histogram
