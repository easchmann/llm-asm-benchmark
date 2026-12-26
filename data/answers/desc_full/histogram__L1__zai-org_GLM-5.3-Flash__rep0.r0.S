# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64: n=%rdi, data=%rsi, nbins=%rdx, hist=%rcx
# Computes: zero hist[0..nbins-1], then hist[data[i]]++ for i in [0,n).

    .text
    .p2align 4
    .globl histogram
    .type histogram, @function
histogram:
    # Save live arguments in callee-saved-safe (call-free) registers.
    # Only rax, rcx, rdx, rdi, rsi, r8-r11 are touched; no calls are made,
    # so caller-saved usage is fine.
    movq    %rsi, %r8           # r8 = data pointer
    movq    %rcx, %r9           # r9 = hist base pointer
    movq    %rdi, %r10          # r10 = n (element count to process)

    # ---- Zero hist[0 .. nbins-1]: nbins * 8 bytes via rep stosq ----
    movq    %rcx, %rdi          # rdi = hist (destination for rep stosq)
    movq    %rdx, %rcx          # rcx = nbins (quadword count)
    xorl    %eax, %eax          # rax = 0 (fill value)
    rep stosq                   # hist[0..nbins-1] = 0
                                # leaves rdi = hist + nbins*8, rcx = 0, rax = 0

    # ---- Counting loop, unrolled 2x ----
    movq    %r10, %rcx
    shrq    $1, %rcx            # rcx = n / 2 (pairs)
    jz      .Ltail1             # n < 2 -> handle remainder directly

.Lloop2:
    movq    (%r8), %r11         # r11 = data[i]
    movq    8(%r8), %rax        # rax = data[i+1]
    incq    (%r9,%r11,8)        # hist[data[i]]++
    incq    (%r9,%rax,8)        # hist[data[i+1]]++
    addq    $16, %r8            # advance data by 2 elements
    decq    %rcx
    jnz     .Lloop2

.Ltail1:
    # Handle the final element when n is odd.
    testq   $1, %r10
    jz      .Ldone
    movq    (%r8), %r11         # r11 = data[n-1]
    incq    (%r9,%r11,8)        # hist[data[n-1]]++

.Ldone:
    ret
.Lsize:
    .size histogram, .Lsize-histogram
