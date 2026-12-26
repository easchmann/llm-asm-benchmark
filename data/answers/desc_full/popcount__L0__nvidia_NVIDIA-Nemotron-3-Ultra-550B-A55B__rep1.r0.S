.text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n (long)
    # rsi = a (const unsigned long *)
    # rdx = counts (long *)

    test    %rdi, %rdi          # if n <= 0, nothing to do (though n >= 1 per spec)
    jle     1f

    mov     %rsi, %r8           # r8 = a
    mov     %rdx, %r9           # r9 = counts
    mov     %rdi, %r10          # r10 = n (loop counter)

2:  # loop over elements
    mov     (%r8), %rax         # load v = a[i]
    xor     %rcx, %rcx          # c = 0
    test    %rax, %rax
    je      3f                  # if v == 0, store 0

4:  # popcount loop: v &= v - 1; c++
    lea     -1(%rax), %rdx      # rdx = v - 1
    and     %rdx, %rax          # v &= v - 1
    inc     %rcx                # c++
    test    %rax, %rax
    jne     4b

3:  # store result
    mov     %rcx, (%r9)         # counts[i] = c
    add     $8, %r8             # advance a pointer
    add     $8, %r9             # advance counts pointer
    dec     %r10                # decrement element count
    jne     2b                  # loop until done

1:
    ret
.size popcount, .-popcount
