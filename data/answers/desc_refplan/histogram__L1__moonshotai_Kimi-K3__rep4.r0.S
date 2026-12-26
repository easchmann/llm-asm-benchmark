# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V calling convention:
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
# Clobbers caller-saved registers only: rax, r8.

    .text
    .globl histogram
    .type histogram, @function
histogram:
    # --- Loop 1: zero out all nbins counters in hist ---
    xorq    %rax, %rax              # b = 0
1:
    cmpq    %rdx, %rax              # b >= nbins ?
    jge     2f
    movq    $0, (%rcx,%rax,8)       # hist[b] = 0
    incq    %rax                    # b++
    jmp     1b

2:
    # --- Loop 2: for each data element, increment its bin ---
    xorq    %rax, %rax              # i = 0
3:
    cmpq    %rdi, %rax              # i >= n ?
    jge     4f
    movq    (%rsi,%rax,8), %r8      # r8 = data[i] (0 <= r8 <= nbins-1)
    incq    (%rcx,%r8,8)            # hist[r8]++
    incq    %rax                    # i++
    jmp     3b

4:
    ret
    .size histogram, .-histogram

    .section .note.GNU-stack,"",@progbits
