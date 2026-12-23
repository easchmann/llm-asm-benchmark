    .text
    .globl  histogram
    .type   histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 argument registers:
#   n     -> rdi
#   data  -> rsi
#   nbins -> rdx
#   hist  -> rcx
#
# Callee-saved / scratch registers used:
#   r8  = n
#   r9  = data pointer
#   r10 = hist pointer
#   r11 = loop index i
#
histogram:
    # Save the pointer/size arguments in registers that
    # are not clobbered by the zeroing loop below.
    movq    %rdi, %r8          # r8  = n
    movq    %rsi, %r9          # r9  = data
    movq    %rcx, %r10         # r10 = hist

    # ---- Phase 1: zero hist[0..nbins-1] -------------------------------
    # Use "rep stosq": rdi = dest, rcx = count, rax = fill value.
    movq    %rdx, %rcx         # rcx = nbins (number of qwords)
    movq    %r10, %rdi         # rdi = hist
    xorl    %eax, %eax         # rax = 0 (value to store)
    cld                        # ensure forward direction for stos
    rep stosq                  # zero nbins qwords starting at hist

    # ---- Phase 2: count occurrences ------------------------------------
    # for (i = 0; i < n; i++)
    #     hist[data[i]]++;
    xorl    %r11d, %r11d       # i = 0
    testq   %r8, %r8
    jz      .Ldone             # n == 0 -> nothing to count (defensive)

.Lcount_loop:
    cmpq    %r8, %r11          # i < n ?
    jae     .Ldone

    movq    (%r9,%r11,8), %rax # rax = data[i]   (0 <= data[i] < nbins)
    incq    (%r10,%rax,8)      # hist[data[i]]++

    incq    %r11
    jmp     .Lcount_loop

.Ldone:
    ret

    .size   histogram, . - histogram
