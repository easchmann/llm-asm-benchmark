    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
#   Computes out[i] = sum_{j=0}^{i} a[j] for 0 <= i < n
prefix_sum:
    xor eax, eax            # sum = 0
    test rdi, rdi
    jz  .Ldone              # If n == 0 (not expected, but safe)

    xor ecx, ecx            # i = 0
.Lloop:
    mov r8, (%rsi, %rcx, 8) # load a[i]
    add rax, r8             # sum += a[i]
    mov %rax, (%rdx, %rcx, 8) # out[i] = sum
    inc rcx
    cmp rcx, rdi
    jl  .Lloop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
