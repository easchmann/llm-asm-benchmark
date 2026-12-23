.globl histogram
.text
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    xor     r10, r10
zero_loop:
    movq    $0, (rcx,r10,8)
    inc     r10
    cmp     r10, rdx
    jl      zero_loop

    xor     r10, r10
main_loop:
    cmp     r10, rdi
    jge     done
    mov     rax, (rsi,r10,8)
    incq    (rcx,rax,8)
    inc     r10
    jmp     main_loop
done:
    ret
