    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Clear hist array: nbins * 8 bytes of zeros
    movq    $0, %rax
    leaq    (%rcx, %rdx, 8), %r11      # end of hist array
    # Use rep stosq to zero out nbins elements
    movq    %rdx, %rcx
    rep stosq

    # Now iterate over data
    testq   %rdi, %rdi
    je      .Ldone

.Lloop:
    cmpq    %rdi, %rax
    je      .Ldone

    # load data[rax]
    movq    (%rsi, %rax, 8), %r8

    # increment hist[r8]
    lock incl (%rcx, %r8, 8)

    incq    %rax
    jmp     .Lloop

.Ldone:
    ret

    .size histogram, .-histogram
