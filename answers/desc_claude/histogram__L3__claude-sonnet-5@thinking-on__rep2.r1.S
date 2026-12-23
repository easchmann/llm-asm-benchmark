.globl histogram
.text
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    xorq    %r10, %r10
zero_loop:
    movq    $0, (%rcx,%r10,8)
    incq    %r10
    cmpq    %rdx, %r10
    jl      zero_loop

    xorq    %r10, %r10
main_loop:
    cmpq    %rdi, %r10
    jge     done
    movq    (%rsi,%r10,8), %rax
    incq    (%rcx,%rax,8)
    incq    %r10
    jmp     main_loop
done:
    ret
