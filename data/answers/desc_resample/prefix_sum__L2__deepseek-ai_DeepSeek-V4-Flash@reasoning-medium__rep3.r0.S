.text
.globl prefix_sum
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor %r8, %r8            # i = 0
    xor %rcx, %rcx          # carry = 0

.Lloop:
    # while (i + 2 <= n)
    lea 2(%r8), %rax        # rax = i + 2
    cmp %rax, %rdi
    jg .Ltail

    # load two longs from a[i]
    movdqu (%rsi,%r8,8), %xmm0   # xmm0 = [a0, a1]

    # prefix sum within pair
    movdqa %xmm0, %xmm1
    pslldq $8, %xmm1             # xmm1 = [0, a0]
    paddq %xmm1, %xmm0           # xmm0 = [a0, a0+a1]

    # broadcast carry
    movq %rcx, %xmm2
    punpcklqdq %xmm2, %xmm2      # xmm2 = [carry, carry]

    # add carry
    paddq %xmm2, %xmm0           # xmm0 = [carry+a0, carry+a0+a1]

    # store result
    movdqu %xmm0, (%rdx,%r8,8)

    # update carry: extract high element (carry+a0+a1)
    pshufd $0xEE, %xmm0, %xmm1   # xmm1 = [high_elem, high_elem]
    movq %xmm1, %rcx             # rcx = new carry

    add $2, %r8
    jmp .Lloop

.Ltail:
    # process remaining 0 or 1 elements
    cmp %r8, %rdi
    jge .Ldone
    movq (%rsi,%r8,8), %rax
    addq %rcx, %rax
    movq %rax, (%rdx,%r8,8)
    inc %r8

.Ldone:
    ret
