    .text
    .globl prefix_sum
prefix_sum:
    # long n in %rdi, const long *a in %rsi, long *out in %rdx
    xor    %rax, %rax                # s = 0

    mov    %rdi, %rcx                # n
    mov    %rdi, %r8                 # copy of n
    shr    $1, %rcx                  # n2 = n / 2
    and    $1, %r8                   # rem = n & 1

    test   %rcx, %rcx
    jz     .Ltail                    # if n2 == 0, skip vector loop

.Lvec:
    movdqu (%rsi), %xmm0             # load a[i], a[i+1]
    movdqa %xmm0, %xmm1
    psrldq $8, %xmm1                 # xmm1 = [0, a[i]]
    paddq  %xmm1, %xmm0              # xmm0 = [a[i], a[i]+a[i+1]]

    movq   %rax, %xmm2
    punpcklqdq %xmm2, %xmm2          # xmm2 = [s, s]
    paddq  %xmm2, %xmm0              # xmm0 = [s+a[i], s+a[i]+a[i+1]]

    movdqu %xmm0, (%rdx)             # store two elements

    movhlps %xmm0, %xmm1             # move high 64 to low
    movq   %xmm1, %rax               # s = xmm0[1] (new running sum)

    add    $16, %rsi
    add    $16, %rdx
    dec    %rcx
    jnz    .Lvec

.Ltail:
    test   %r8, %r8
    jz     .Ldone

    movq   (%rsi), %rcx              # load last element a[i]
    add    %rcx, %rax                # s += a[i]
    movq   %rax, (%rdx)              # out[i] = s

.Ldone:
    ret
