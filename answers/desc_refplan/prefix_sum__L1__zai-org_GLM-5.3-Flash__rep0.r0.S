# void prefix_sum(long n, const long *a, long *out)
# System V x86-64, GNU assembler, AT&T syntax.
# n in rdi, a in rsi, out in rdx.
# Uses: rcx = index i, rax = running sum, r8 = temporary. All caller-saved.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    xor     %eax, %eax          # rax = 0 (running sum s)
    xor     %ecx, %ecx          # rcx = 0 (index i)
    jmp     .Lcheck             # n >= 1 always, but do a checked loop for safety

.Lloop:
    addq    %r8, %rax           # s = s + a[i]
    movq    %rax, (%rdx,%rcx,8) # out[i] = s
    incq    %rcx                # i = i + 1

.Lcheck:
    cmpq    %rdi, %rcx
    jae     .Ldone              # i >= n -> done
    movq    (%rsi,%rcx,8), %r8  # r8 = a[i]
    jmp     .Lloop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
