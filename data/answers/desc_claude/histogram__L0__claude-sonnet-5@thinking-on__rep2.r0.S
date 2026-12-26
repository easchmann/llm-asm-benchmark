.text
.globl histogram
.type histogram, @function
histogram:
    # Incoming args (System V AMD64):
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    movq    %rdi, %r8        # r8 = n
    movq    %rsi, %r9        # r9 = data
    movq    %rcx, %r11       # r11 = hist (keep original pointer)

    # Zero hist[0 .. nbins-1] using rep stosq
    movq    %rcx, %rdi       # rdi = dest pointer for stosq
    movq    %rdx, %rcx       # rcx = count = nbins
    xorq    %rax, %rax       # value to store = 0
    rep stosq

    # Accumulate histogram
    xorq    %rax, %rax       # i = 0
.Lloop:
    cmpq    %r8, %rax
    jge     .Ldone
    movq    (%r9,%rax,8), %r10   # r10 = data[i]
    incq    (%r11,%r10,8)        # hist[data[i]]++
    incq    %rax
    jmp     .Lloop
.Ldone:
    ret

.size histogram, .-histogram
