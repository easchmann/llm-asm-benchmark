# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

    .globl prefix_sum
    .text
prefix_sum:
    xor     %rax, %rax          # running sum
    xor     %rcx, %rcx          # index

.Lloop:
    cmp     %rdi, %rcx
    jge     .Ldone
    movq    (%rsi,%rcx,8), %r8
    addq    %r8, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret
