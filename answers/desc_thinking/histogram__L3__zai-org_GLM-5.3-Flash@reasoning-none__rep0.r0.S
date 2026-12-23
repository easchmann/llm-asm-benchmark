# void histogram(long n, const long *data, long nbins, long *hist);
#
# System V AMD64 ABI:
#   %rdi = n        (number of elements in data)
#   %rsi = data     (pointer to n longs)
#   %rdx = nbins    (number of bins)
#   %rcx = hist     (pointer to nbins longs, output only)
#
# Every value in data is in [0, nbins-1]. hist[b] receives the number
# of occurrences of the value b.

    .text
    .p2align 4
    .globl histogram
    .type histogram, @function

histogram:
    cld                             # string ops need DF=0 (ABI already guarantees it)

    movq %rdi, %r11                 # r11 = running element count
    movq %rcx, %r10                 # r10 = hist base pointer

    # ----------------------------------------------------------------
    # 1) Zero hist[0 .. nbins-1]
    # ----------------------------------------------------------------
    movq %rdx, %rcx                 # rcx = nbins (number of qwords)
    movq %r10, %rdi                 # rdi = hist
    xorl %eax, %eax                 # value to store = 0
    rep stosq                       # hist[0..nbins-1] = 0
                                    # (rcx and rdi are consumed; nbins is
                                    #  no longer needed afterwards)

    # ----------------------------------------------------------------
    # 2) Count: for each element v in data, do hist[v]++
    # ----------------------------------------------------------------
    testq %r11, %r11
    je .Ldone                       # (n >= 1 per spec, but be safe)

    cmpq $4, %r11
    jb .Ltail                       # fewer than 4 elements

.Lloop4:                            # main loop: 4 elements per iteration
    movq 0(%rsi), %rax              # v0 = data[i+0]
    movq 8(%rsi), %rdx              # v1 = data[i+1]
    movq 16(%rsi), %r8              # v2 = data[i+2]
    movq 24(%rsi), %r9              # v3 = data[i+3]
    incq (%r10,%rax,8)              # hist[v0]++
    incq (%r10,%rdx,8)              # hist[v1]++
    incq (%r10,%r8,8)               # hist[v2]++
    incq (%r10,%r9,8)               # hist[v3]++
    addq $32, %rsi                  # advance data by 4 longs
    subq $4, %r11
    cmpq $4, %r11
    jae .Lloop4                     # while (remaining >= 4)

.Ltail:                             # handle remaining 1..3 elements
    testq %r11, %r11
    je .Ldone
.Lloop1:
    movq (%rsi), %rax               # v = *data
    incq (%r10,%rax,8)              # hist[v]++
    addq $8, %rsi
    decq %r11
    jne .Lloop1

.Ldone:
    ret

    .size histogram, .-histogram
