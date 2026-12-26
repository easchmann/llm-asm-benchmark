    .text
    .globl popcount
    .type popcount,@function

# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    xor     %rcx, %rcx          # i = 0

.Louter:
    cmp     %rcx, %rdi          # compare n - i
    jle     .Ldone              # if n <= i, done

    mov     (%rsi,%rcx,8), %rax # v = a[i]
    xor     %r8, %r8            # c = 0

.Linner:
    test    %rax, %rax
    je      .Lstore             # while (v) ...

    lea     -1(%rax), %r9
    and     %r9, %rax           # v &= v - 1
    inc     %r8                 # c++
    jmp     .Linner

.Lstore:
    mov     %r8, (%rdx,%rcx,8)  # counts[i] = c
    inc     %rcx                # i++
    jmp     .Louter

.Ldone:
    ret

    .size popcount, .-popcount
