    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
#
# Implementation: 
#   - Processes two elements per iteration with SSE2.
#   - Maintains running sum in rax.
#   - Handles the case of odd n with a scalar tail.

prefix_sum:
    movq    $0, %rax            # carry = 0
    movq    %rdi, %rcx          # rcx = n
    andq    $-2, %rcx          # rcx = n & ~1 (even part)
    xorl    %r8d, %r8d          # i = 0

    testq   %rcx, %rcx
    jz      .Lscalar            # if no pairs, go to tail

.Lvector:
    cmpq    %rcx, %r8
    jge     .Lscalar            # if i >= evenpart, done with pairs

    movdqu  (%rsi,%r8,8), %xmm0 # load a[i], a[i+1]
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1           # xmm1 = [0, a[i]]
    paddq   %xmm1, %xmm0        # xmm0 = [a[i], a[i]+a[i+1]]

    movq    %rax, %xmm2
    punpcklqdq %xmm2, %xmm2     # xmm2 = [carry, carry]
    paddq   %xmm2, %xmm0        # add previous running sum

    movdqu  %xmm0, (%rdx,%r8,8) # store pair

    # update carry with sum of the whole pair
    pshufd  $0xEE, %xmm0, %xmm3
    movq    %xmm3, %rax

    addq    $2, %r8
    jmp     .Lvector

.Lscalar:
    cmpq    %rdi, %r8
    jge     .Ldone

    movq    (%rsi,%r8,8), %r10  # load a[i]
    addq    %r10, %rax
    movq    %rax, (%rdx,%r8,8)  # store out[i]

.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum
