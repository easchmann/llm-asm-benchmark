# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Counts occurrences: hist[b] = |{ i : data[i] == b }| for 0 <= b < nbins.
# Zeros hist first (rep stosq), then performs a scatter-increment loop
# over data.

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # rbx = data pointer (current)
    movq    %rsi, %rbx
    # r13 = hist base
    movq    %rcx, %r13
    # r12 = data end = data + n*8
    leaq    (%rsi, %rdi, 8), %r12
    # r10 = start of last pair boundary (end - 8)
    leaq    -8(%r12), %r10

    # ---------------- zero hist[0 .. nbins-1] ----------------
    movq    %rcx, %rdi          # rdi = hist
    movq    %rdx, %rcx          # rcx = nbins (quadword count)
    xorl    %eax, %eax
    rep stosq                   # fills hist with zeros, clobbers rcx/rdi

    # ---------------- main scatter loop (pairs) ----------------
.Lpairs:
    cmpq    %r10, %rbx
    jae     .Ltail
    movq    (%rbx), %rax
    incq    (%r13, %rax, 8)
    movq    8(%rbx), %rax
    incq    (%r13, %rax, 8)
    addq    $16, %rbx
    jmp     .Lpairs

.Ltail:
    cmpq    %r12, %rbx
    jae     .Ldone
    movq    (%rbx), %rax
    incq    (%r13, %rax, 8)

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   histogram, .-histogram
