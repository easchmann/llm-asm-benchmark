    .globl histogram
    .text
    .p2align 4

histogram:
    # Arguments (System V x86-64):
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Save nbins and hist pointer since rep stosq will clobber rdx and rcx
    mov r11, rdx          # r11 = nbins
    mov r10, rcx          # r10 = hist base pointer

    # Zero out hist array using rep stosq
    # hist has nbins elements, each 8 bytes
    mov rax, 0
    mov rcx, r10          # destination = hist
    mov rdx, r11          # count = nbins
    rep stosq

    # Main loop: iterate over data and increment histogram bins
    # rsi = data base, rdi = n, r10 = hist base
    # We'll use r8 as index i

    test rdi, rdi
    je 1f                 # if n == 0, skip loop (though n >= 1 per spec)

    mov r8, 0

.Lloop:
    # Load data[i] into r9
    mov r9, 8(%rsi, %r8, 8)

    # Increment hist[data[i]]
    # hist[bin] is at r10 + bin*8
    addq $1, 8(%r10, %r9, 8)

    # Next iteration
    inc r8
    cmp r8, rdi
    jl .Lloop

1:
    ret
