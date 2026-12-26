    .text
    .globl histogram
histogram:
    # void histogram(long n, const long *data, long nbins, long *hist)
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Zero out hist (all nbins entries set to 0)
    vpxor %ymm0, %ymm0, %ymm0          # ymm0 = 0
    mov %rcx, %r8                      # r8 = hist pointer
    mov %rdx, %r9                      # r9 = nbins
    xor %r10, %r10                     # r10 = element index
    mov %r9, %r11
    shr $2, %r11                       # number of 4‑element groups
    test %r11, %r11
    jz 2f
1:  vmovdqu %ymm0, (%r8,%r10,8)        # store 4 zeros
    add $4, %r10
    dec %r11
    jnz 1b
2:  # handle remaining 0–3 elements
    mov %r9, %r11
    and $3, %r11
    test %r11, %r11
    jz 4f
3:  movq $0, (%r8,%r10,8)              # store one zero
    inc %r10
    dec %r11
    jnz 3b
4:
    # Count occurrences
    mov %rdi, %r10                     # r10 = n
    xor %r9, %r9                       # r9 = i (index into data)
    test %r10, %r10
    jz 6f

    # Unroll the count loop by 4
    mov %r10, %r11
    shr $2, %r11                       # number of 4‑element groups
    test %r11, %r11
    jz 5f
.Lcount_loop4:
    mov (%rsi,%r9,8), %rax             # data[i]
    incq (%r8,%rax,8)                  # hist[data[i]]++
    mov 8(%rsi,%r9,8), %rax            # data[i+1]
    incq (%r8,%rax,8)
    mov 16(%rsi,%r9,8), %rax           # data[i+2]
    incq (%r8,%rax,8)
    mov 24(%rsi,%r9,8), %rax           # data[i+3]
    incq (%r8,%rax,8)
    add $4, %r9
    dec %r11
    jnz .Lcount_loop4

    # Handle remaining 0–3 elements
5:
    mov %r10, %r11
    and $3, %r11
    test %r11, %r11
    jz 6f
.Lcount_rem:
    mov (%rsi,%r9,8), %rax
    incq (%r8,%rax,8)
    inc %r9
    dec %r11
    jnz .Lcount_rem

6:
    vzeroupper                         # clear upper bits of YMM registers
    ret
