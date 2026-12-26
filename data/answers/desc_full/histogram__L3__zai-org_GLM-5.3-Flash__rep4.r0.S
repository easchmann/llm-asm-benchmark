# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64 ABI: rdi = n, rsi = data, rdx = nbins, rcx = hist
#
# Zeroes hist[0..nbins-1], then increments hist[data[i]] for each i.
# Uses SSE (movdqu) for fast zeroing and scalar logic for counting.
    .text
    .globl histogram
    .type  histogram, @function
histogram:
    # r9  = remaining bins to zero
    # r8  = current hist pointer for zeroing
    movq %rdx, %r9
    movq %rcx, %r8
    pxor %xmm0, %xmm0            # 16 zero bytes

.Lzero_loop:
    cmpq $2, %r9
    jb   .Lzero_tail
    movdqu %xmm0, (%r8)          # zero two longs (16 bytes) at a time
    addq $16, %r8
    subq $2, %r9
    jnz  .Lzero_loop
    # r9 == 0 here
    jmp  .Lcount_init

.Lzero_tail:
    testq %r9, %r9
    jz   .Lcount_init
    xorl %eax, %eax
    movq %rax, (%r8)             # zero the remaining single long

.Lcount_init:
    xorl %r10d, %r10d            # i = 0

.Lcount_loop:
    cmpq %rdi, %r10
    jae  .Ldone                  # i >= n -> done
    movq (%rsi,%r10,8), %rax     # v = data[i], guaranteed in [0, nbins-1]
    incq (%rcx,%rax,8)           # hist[v]++
    incq %r10
    jmp  .Lcount_loop

.Ldone:
    ret
    .size histogram, .-histogram
