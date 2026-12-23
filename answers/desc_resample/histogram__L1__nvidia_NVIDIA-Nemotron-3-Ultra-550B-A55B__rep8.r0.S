.section .text
.globl histogram
.type histogram, @function
histogram:
    # System V AMD64 ABI: rdi=n, rsi=data, rdx=nbins, rcx=hist
    mov %rdi, %r8          # save n
    mov %rsi, %r9          # save data
    mov %rcx, %r10         # save hist

    # Zero hist array (nbins elements)
    mov %r10, %rdi         # hist -> rdi for stosq
    mov %rdx, %rcx         # nbins -> rcx (count)
    xor %rax, %rax         # zero value
    rep stosq              # memset(hist, 0, nbins*8)

    # Loop over data array
    mov %r8, %rcx          # n -> loop counter
    test %rcx, %rcx
    jz .Ldone              # n >= 1 per spec, but handle zero anyway
    mov %r9, %rsi          # data pointer
.Lloop:
    mov (%rsi), %rax       # load data[i]
    add $8, %rsi           # advance to next element
    incq (%r10, %rax, 8)   # hist[data[i]]++
    dec %rcx
    jnz .Lloop
.Ldone:
    ret
