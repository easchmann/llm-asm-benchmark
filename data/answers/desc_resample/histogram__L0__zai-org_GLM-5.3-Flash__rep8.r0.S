# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n = rdi, data = rsi, nbins = rdx, hist = rcx
# Computes:
#   for (b = 0; b < nbins; b++) hist[b] = 0;
#   for (i = 0; i < n; i++)     hist[data[i]]++;

    .text
    .globl histogram
    .p2align 4

histogram:
    # Save the arguments we need across the zeroing loop
    # (rep stosq clobbers rdi, rcx, rax)
    movq    %rcx, %r9               # r9 = hist
    movq    %rsi, %r8               # r8 = data

    # ---- Zero hist[0 .. nbins-1] ----
    movq    %rdx, %rcx              # rcx = number of longs to zero
    movq    %r9,  %rdi              # rdi = hist (rep stosq destination)
    xorl    %eax, %eax              # rax = 0 (fill value)
    rep stosq                       # store 0 to hist[0..nbins-1]
                                    # (DF is guaranteed clear by the ABI)

    # ---- Histogram accumulation ----
    xorl    %r10d, %r10d            # r10 = i = 0
    cmpq    %rdi, %r10
    jge     .Ldone                  # handle n = 0 defensively

.Linc_loop:
    movq    (%r8,%r10,8), %rax      # rax = data[i]  (guaranteed 0 <= rax < nbins)
    incq    (%r9,%rax,8)            # hist[data[i]]++
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Linc_loop

.Ldone:
    ret
