# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V AMD64 arguments:
#   %rdi = n      (number of elements in data, >= 1)
#   %rsi = data   (input array of n longs)
#   %rdx = nbins  (number of elements in hist, >= 1)
#   %rcx = hist   (output array of nbins longs)
#
# Clobbers: %rax, %rcx, %rdx, %rsi, %r10, %ymm0
# No stack frame, no calls, no callee-saved registers.

    .text
    .globl  histogram
    .type   histogram, @function
    .p2align 4
histogram:

    # Keep the original hist base in r10; rcx is used as the zeroing cursor.
    movq    %rcx, %r10

    # ---------------- zero hist[0 .. nbins-1] ----------------
    vpxor   %ymm0, %ymm0, %ymm0

    cmpq    $16, %rdx               # >= 16 longs? four 32-byte stores per iteration
    jb      .Lzero4
    .p2align 4
.Lzero16:
    vmovups %ymm0, 0(%rcx)
    vmovups %ymm0, 32(%rcx)
    vmovups %ymm0, 64(%rcx)
    vmovups %ymm0, 96(%rcx)
    addq    $128, %rcx
    subq    $16, %rdx
    cmpq    $16, %rdx
    jae     .Lzero16

.Lzero4:
    cmpq    $4, %rdx                # >= 4 longs? one 32-byte store per iteration
    jb      .LzeroRest
    .p2align 4
.Lzero4Loop:
    vmovups %ymm0, (%rcx)
    addq    $32, %rcx
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Lzero4Loop

.LzeroRest:
    testq   %rdx, %rdx              # scalar: 0..3 leftover longs
    je      .Lcount
    .p2align 4
.LzeroRestLoop:
    movq    $0, (%rcx)
    addq    $8, %rcx
    subq    $1, %rdx
    jne     .LzeroRestLoop

    # ---------------- counting pass ----------------
.Lcount:
    movq    %r10, %rcx              # rcx = hist base again
    leaq    (%rsi,%rdi,8), %rdx     # rdx = one-past-end of data

    .p2align 4
.LcountLoop:
    movq    (%rsi), %rax            # rax = data[i]   (0 <= rax < nbins)
    incq    (%rcx,%rax,8)           # hist[data[i]]++
    addq    $8, %rsi
    cmpq    %rdx, %rsi
    jb      .LcountLoop

    vzeroupper
    ret

    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
