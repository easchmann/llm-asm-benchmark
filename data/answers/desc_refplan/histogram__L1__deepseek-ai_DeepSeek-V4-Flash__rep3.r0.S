.globl histogram
histogram:
    // rdi = n, rsi = data, rdx = nbins, rcx = hist

    // Clear hist (nbins elements)
    xor %eax, %eax                 // eax = 0 (also zero-extends to rax)
    test %rdx, %rdx
    jz .clear_done
.clear_loop:
    mov %rax, (%rcx, %rax, 8)      // hist[rax] = 0 (but rax is the index)
    inc %rax
    cmp %rdx, %rax
    jl .clear_loop
.clear_done:

    // Counting loop
    xor %eax, %eax                 // i = 0
    test %rdi, %rdi
    jz .count_done
.count_loop:
    mov (%rsi, %rax, 8), %r8       // r8 = data[i]
    incq (%rcx, %r8, 8)            // hist[data[i]]++
    inc %rax
    cmp %rdi, %rax
    jl .count_loop
.count_done:

    ret
