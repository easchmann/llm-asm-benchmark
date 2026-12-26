.globl popcount
.type popcount, @function

.text
popcount:
    # rdi = n (long)
    # rsi = a (const unsigned long *)
    # rdx = counts (long *)

    test    %rdi, %rdi
    jle     .Ldone                # if n <= 0, return

    xor     %eax, %eax            # i = 0

.Lloop:
    movq    (%rsi,%rax,8), %rcx   # load a[i]
    popcnt  %rcx, %rcx            # count bits
    movq    %rcx, (%rdx,%rax,8)   # store to counts[i]
    inc     %rax                  # i++
    cmp     %rax, %rdi
    jg      .Lloop

.Ldone:
    ret

.size popcount, .-popcount
