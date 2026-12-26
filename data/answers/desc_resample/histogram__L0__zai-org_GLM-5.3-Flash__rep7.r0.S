# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n = rdi, data = rsi, nbins = rdx, hist = rcx
#
# Computes:
#   for (b = 0; b < nbins; b++) hist[b] = 0;
#   for (i = 0; i < n; i++) hist[data[i]]++;
#
# All values in data are known to be in [0, nbins-1], so no bounds
# checks are needed. The core loop is unrolled x2: the load of the
# next data element is issued before the memory increment of the
# current one so the loads pipeline ahead of the serialized
# read-modify-write on the histogram array.

    .text
    .globl  histogram
    .type   histogram, @function

histogram:
    /* Save arguments across the rep stosq (which clobbers rdi, rcx,
       and rax; rsi is untouched). */
    movq    %rdi, %r9               # r9  = n (element count)
    movq    %rcx, %r8               # r8  = hist base pointer

    /* ---- Zero-fill: hist[b] = 0 for b in [0, nbins) ---- */
    xorl    %eax, %eax              # value to store
    movq    %rcx, %rdi              # rdi = hist (rep stos destination)
    movq    %rdx, %rcx              # rcx = nbins (rep count)
    rep stosq                       # DF=0 per ABI; stores nbins qwords

    /* ---- Set up accumulation loop registers ---- */
    movq    %r8, %rdx               # rdx = hist
    movq    %r9, %rcx               # rcx = remaining count i.e. n
    # rsi = data pointer (preserved through rep stos)

    /* ---- Main loop: process two elements per iteration ---- */
    cmpq    $2, %rcx
    jb      .Ltail

.Lloop2:
    movq    (%rsi), %rax            # d0 = data[i]
    movq    8(%rsi), %r10           # d1 = data[i+1]  (issued early)
    incq    (%rdx,%rax,8)           # hist[d0]++
    incq    (%rdx,%r10,8)           # hist[d1]++
    addq    $16, %rsi               # advance data by 2 elements
    subq    $2, %rcx                # remaining -= 2
    cmpq    $2, %rcx
    jae     .Lloop2

    /* ---- Handle the single leftover element when n is odd ---- */
.Ltail:
    testq   %rcx, %rcx
    je      .Ldone
    movq    (%rsi), %rax            # d = data[i]
    incq    (%rdx,%rax,8)           # hist[d]++

.Ldone:
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
