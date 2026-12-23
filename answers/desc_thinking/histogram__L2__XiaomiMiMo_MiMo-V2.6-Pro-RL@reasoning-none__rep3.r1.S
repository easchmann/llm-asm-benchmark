        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        # Arguments:
        # rdi = n
        # rsi = data
        # rdx = nbins
        # rcx = hist

        # Clear hist array (counts are 0)
        movq    %rcx, %r8       # r8 = hist pointer
        movq    %rdx, %r9       # r9 = nbins
        xorq    %r10, %r10      # r10 = counter
.Lclr_loop:
        cmpq    %r9, %r10
        jge     .Lclr_done
        movq    $0, (%r8, %r10, 8)
        incq    %r10
        jmp     .Lclr_loop
.Lclr_done:

        # rdi = n
        movq    %rdi, %r10      # r10 = n
        xorq    %r11, %r11      # r11 = loop index

.Lloop:
        cmpq    %r10, %r11
        jge     .Ldone

        # load data[i] into rax
        movq    (%rsi, %r11, 8), %rax

        # increments counter at hist[b]
        incq    (%rcx, %rax, 8)

        incq    %r11
        jmp     .Lloop

.Ldone:
        ret
        .size   histogram, .-histogram
