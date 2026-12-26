.section .text
.globl histogram
.type histogram, @function
histogram:
    /* Clear hist array: for b in 0..nbins-1: hist[b] = 0 */
    /* rcx = hist, rdx = nbins */
    xorq %rax, %rax              # rax = bin index
.clear_loop:
    movq $0, (%rcx, %rax, 8)     # hist[rax] = 0
    incq %rax
    cmpq %rdx, %rax
    jl .clear_loop

    /* Count data elements: for i in 0..n-1: hist[data[i]]++ */
    /* rsi = data, rdi = n, rcx = hist */
    xorq %rax, %rax              # rax = data index
.count_loop:
    movq (%rsi, %rax, 8), %r8    # r8 = data[rax]
    incq (%rcx, %r8, 8)          # hist[r8]++
    incq %rax
    cmpq %rdi, %rax
    jl .count_loop

    ret
.size histogram, .-histogram
