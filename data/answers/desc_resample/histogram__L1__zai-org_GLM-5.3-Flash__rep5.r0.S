    .text
    .globl  histogram
    .type   histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# System V AMD64:
#   %rdi = n
#   %rsi = data
#   %rdx = nbins
#   %rcx = hist
#
# Register usage:
#   %r9  = hist base pointer
#   %r8  = nbins
#   %r10 = scratch pointer for zeroing
#   %rax = counters / scratch
#   %rdx = scratch (element index)
histogram:
    movq    %rcx, %r9           # %r9 = hist
    movq    %rdx, %r8           # %r8 = nbins

    # ----------------------------------------------------------------
    # Zero hist[0 .. nbins-1]
    # ----------------------------------------------------------------
    vpxor   %xmm0, %xmm0, %xmm0 # %xmm0 = 0 (four qwords' worth)
    movq    %r8, %rax           # %rax = remaining elements to zero
    movq    %r9, %r10           # %r10 = current pointer

.Lzero_vec:
    cmpq    $4, %rax
    jb      .Lzero_tail
    vmovups %xmm0, (%r10)       # zero 4 longs (32 bytes)
    addq    $32, %r10
    subq    $4, %rax
    jmp     .Lzero_vec

.Lzero_tail:
    testq   %rax, %rax
    jz      .Lzero_done
    movq    $0, (%r10)          # zero one long
    addq    $8, %r10
    decq    %rax
    jmp     .Lzero_tail

.Lzero_done:
    # ----------------------------------------------------------------
    # Count loop:
    #   for i = n-1 down to 0:
    #       hist[data[i]]++
    # ----------------------------------------------------------------
    testq   %rdi, %rdi
    jz      .Ldone
    movq    %rdi, %rax          # %rax = i counter

.Lcount:
    movq    (%rsi), %rdx        # %rdx = data[i]
    incq    (%r9, %rdx, 8)      # hist[data[i]] += 1
    addq    $8, %rsi
    decq    %rax
    jnz     .Lcount

.Ldone:
    ret

    .size   histogram, . - histogram
    .section .note.GNU-stack, "", @progbits
