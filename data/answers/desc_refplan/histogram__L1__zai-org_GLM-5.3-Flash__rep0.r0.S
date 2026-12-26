# void histogram(long n, const long *data, long nbins, long *hist)
# System V: n = rdi, data = rsi, nbins = rdx, hist = rcx
# Only caller-saved registers are used (rax, rdx as scratch, r8).

    .text
    .globl histogram
    .type histogram, @function
histogram:
    # ---- Loop 1: clear hist[0 .. nbins-1] ----
    xorl    %eax, %eax              # b = 0
.Lclear_loop:
    cmpq    %rdx, %rax              # b < nbins ?
    jge     .Lclear_done
    movq    $0, (%rcx,%rax,8)       # hist[b] = 0
    incq    %rax
    jmp     .Lclear_loop
.Lclear_done:

    # ---- Loop 2: counting ----
    xorl    %eax, %eax              # i = 0
.Lcount_loop:
    cmpq    %rdi, %rax              # i < n ?
    jge     .Lcount_done
    movq    (%rsi,%rax,8), %r8      # r8 = data[i]
    incq    (%rcx,%r8,8)            # hist[data[i]] += 1
    incq    %rax
    jmp     .Lcount_loop
.Lcount_done:
    ret
    .size histogram, .-histogram
