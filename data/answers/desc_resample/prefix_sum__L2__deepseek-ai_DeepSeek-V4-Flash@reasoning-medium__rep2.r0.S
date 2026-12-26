.text
.globl prefix_sum
# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
# Uses SSE2 to process two elements per iteration.
prefix_sum:
    xorq %r8, %r8              # running prefix sum = 0
    movq %rdi, %rax
    andq $-2, %rax             # rax = n rounded down to even (number of elements in pairs)
    xorl %ecx, %ecx            # i = 0 (element index)

.Lloop:
    cmpq %rcx, %rax
    jle .Lremainder

    # Load two longs: a[i] and a[i+1]
    movdqu (%rsi,%rcx,8), %xmm0   # xmm0 = [a[i], a[i+1]]
    movdqa %xmm0, %xmm1
    psrldq $8, %xmm1              # xmm1 = [0, a[i]]
    paddq %xmm1, %xmm0            # xmm0 = [a[i], a[i] + a[i+1]]

    # Add running sum to both elements
    movq %r8, %xmm2               # xmm2 = [running, 0]
    punpcklqdq %xmm2, %xmm2       # xmm2 = [running, running]
    paddq %xmm2, %xmm0            # out[i]   = running + a[i]
                                  # out[i+1] = running + a[i] + a[i+1]

    movdqu %xmm0, (%rdx,%rcx,8)   # store out[i], out[i+1]

    # Update running sum: add a[i] and a[i+1] scalar
    movq (%rsi,%rcx,8), %r9
    movq 8(%rsi,%rcx,8), %r10
    addq %r9, %r8
    addq %r10, %r8

    addq $2, %rcx
    jmp .Lloop

.Lremainder:
    # If n is odd, process the last element
    testq $1, %rdi
    jz .Ldone
    movq (%rsi,%rcx,8), %r9
    addq %r9, %r8
    movq %r8, (%rdx,%rcx,8)

.Ldone:
    ret
