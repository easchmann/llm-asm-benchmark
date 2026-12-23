    .text
    .globl prefix_sum
# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xor    %eax, %eax          # carry = 0
    xor    %ecx, %ecx          # i = 0
    cmp    %rdi, %rcx          # if (i >= n) exit
    jge    .done
.Lloop:
    mov    (%rsi,%rcx,8), %r8  # load a[i]
    add    %r8, %rax           # carry += a[i]
    mov    %rax, (%rdx,%rcx,8) # out[i] = carry
    inc    %rcx                # i++
    cmp    %rdi, %rcx
    jl     .Lloop
.done:
    ret
