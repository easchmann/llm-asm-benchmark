    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n (>= 1), rsi = a, rdx = out
#
# s = 0; for (i = 0; i < n; i++) { s += a[i]; out[i] = s; }
#
# Scalar, 4x unrolled. Uses only general-purpose registers that are
# caller-saved (rax, rcx, rsi, rdi, r8-r11), so no prologue is needed.

prefix_sum:
    xorl    %eax, %eax              # s = 0
    xorl    %ecx, %ecx              # i = 0

    movq    %rdi, %r8               # r8 = n   (keep full n here)
    movq    %rdi, %r9
    andq    $-4, %r9                # r9 = n & ~3  (unrolled bound)
    je      .Ltail

.Lloop4:
    movq    (%rsi,%rcx,8), %r10     # x0 = a[i+0]
    movq    8(%rsi,%rcx,8), %r11    # x1 = a[i+1]
    addq    %rax, %r10              # p0 = s + x0
    addq    %r10, %r11              # p1 = p0 + x1
    movq    %r10, (%rdx,%rcx,8)
    movq    %r11, 8(%rdx,%rcx,8)

    movq    16(%rsi,%rcx,8), %r10   # x2
    movq    24(%rsi,%rcx,8), %rdi   # x3
    addq    %r11, %r10              # p2 = p1 + x2
    addq    %r10, %rdi              # p3 = p2 + x3
    movq    %r10, 16(%rdx,%rcx,8)
    movq    %rdi, 24(%rdx,%rcx,8)

    movq    %rdi, %rax              # s = p3

    addq    $4, %rcx
    cmpq    %r9, %rcx
    jb      .Lloop4

.Ltail:
    cmpq    %r8, %rcx
    jae     .Ldone

.Lloop1:
    addq    (%rsi,%rcx,8), %rax     # s += a[i]
    movq    %rax, (%rdx,%rcx,8)     # out[i] = s
    addq    $1, %rcx
    cmpq    %r8, %rcx
    jb      .Lloop1

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
