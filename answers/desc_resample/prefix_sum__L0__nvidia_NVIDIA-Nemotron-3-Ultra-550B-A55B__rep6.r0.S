.section .text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    mov     %rdi, %rcx            # rcx = n
    test    %rcx, %rcx
    jle     .Lend                 # if n <= 0 return (n>=1 per spec, but safe)

    xor     %r8, %r8              # r8 = running sum s = 0

    # Compute end pointer for a (exclusive)
    lea     (%rsi,%rcx,8), %rax   # rax = a + n*8 (end of a)

.Lloop:
    mov     (%rsi), %r9           # load a[i]
    add     %r9, %r8              # s += a[i]
    mov     %r8, (%rdx)           # out[i] = s

    add     $8, %rsi              # advance a pointer
    add     $8, %rdx              # advance out pointer

    cmp     %rax, %rsi            # reached end?
    jne     .Lloop

.Lend:
    ret

.size prefix_sum, .-prefix_sum
