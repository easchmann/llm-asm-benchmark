# GNU assembler, AT&T syntax, x86-64 Linux
# System V calling convention
# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n (counter)
    # rsi = a (input pointer)
    # rdx = out (output pointer)
    # rax = accumulator (sum)
    # rcx = temp

    xor     rax, rax          # sum = 0

.Lloop:
    test    rdi, rdi
    jz      .Ldone

    mov     rcx, [rsi]        # rcx = a[i]
    add     rax, rcx          # sum += a[i]
    mov     [rdx], rax        # out[i] = sum

    add     rsi, 8            # a += 1 element
    add     rdx, 8            # out += 1 element
    dec     rdi               # counter--

    jmp     .Lloop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
