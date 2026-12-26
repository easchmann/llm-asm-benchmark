    .file   "prefix_sum.S"
    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    mov     $0, %rcx          # index i
    xor     %rax, %rax        # running sum = 0

.Lloop:
    mov     (%rsi, %rcx, 8), %r8   # a[i]
    add     %r8, %rax              # rax += a[i]
    mov     %rax, (%rdx, %rcx, 8)  # out[i] = rax
    inc     %rcx
    cmp     %rdi, %rcx
    jne     .Lloop

    ret

    .size   prefix_sum, .-prefix_sum
