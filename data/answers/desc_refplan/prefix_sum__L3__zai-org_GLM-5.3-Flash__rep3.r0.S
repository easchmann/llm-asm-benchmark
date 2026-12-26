# void prefix_sum(long n, const long *a, long *out)
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI
#
# out[i] = a[0] + a[1] + ... + a[i]  (inclusive prefix sum)

    .text
    .globl prefix_sum
prefix_sum:
    # Registers on entry (System V):
    #   rdi = n
    #   rsi = a
    #   rdx = out
    #
    # Internal use:
    #   rcx = element index i
    #   rax = running sum
    #   r8  = scratch

    xor     %eax, %eax          # rax = 0 (running sum)
    xor     %ecx, %ecx          # i = 0
    test    %rdi, %rdi
    je      .Ldone              # n == 0: nothing to do (defensive; n >= 1 guaranteed)

.Lloop:
    mov     (%rsi,%rcx,8), %r8  # r8 = a[i]
    add     %r8, %rax           # rax += a[i]
    mov     %rax, (%rdx,%rcx,8) # out[i] = rax
    inc     %rcx                # ++i
    cmp     %rdi, %rcx          # i vs n
    jb      .Lloop              # loop while i < n

.Ldone:
    ret
