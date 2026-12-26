.globl prefix_sum
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    mov (%rsi), %rax        # rax = a[0]
    mov %rax, (%rdx)        # out[0] = a[0]
    dec %rdi                # n-1 remaining
    jz .L_done               # if n==1, return

    # set pointers to next positions
    add $8, %rsi
    add $8, %rdx

    # vector count = (n-1) / 2
    mov %rdi, %rcx
    shr $1, %rcx            # pairs
    jz .L_tail

.L_vector_loop:
    movdqu (%rsi), %xmm1   # load a[i], a[i+1]
    movdqa %xmm1, %xmm2
    psrldq $8, %xmm2        # xmm2 = [0, a[i]]
    paddq %xmm2, %xmm1      # xmm1 = [a[i], a[i+1]+a[i]]

    # broadcast rax
    movq %rax, %xmm0
    punpcklqdq %xmm0, %xmm0
    paddq %xmm0, %xmm1      # add running sum

    movdqu %xmm1, (%rdx)    # store out[i], out[i+1]

    # update rax = sum of two loaded elements
    # use loaded before modification: we had xmm1 = [a[i], a[i+1]] 
    # but we overwrote; easier: compute from stored output
    movq (%rdx), %r8        # r8 = out[i]
    movq 8(%rdx), %r9       # r9 = out[i+1]
    # we need sum of a[i]+a[i+1] = out[i]+out[i+1] - 2*prev_rax
    # recalc from the originals? Efficient: keep original
    # Instead compute sum of original loaded values:
    movdqu -16(%rsi), %xmm3 # re-load original (since pointer advanced below)
    movdqa %xmm3, %xmm4
    psrldq $8, %xmm4
    paddq %xmm4, %xmm3      # now [a[i], a[i]+a[i+1]]? Not exactly.
    # Better: recover sum = out[i+1] - out[i] + out[i]? that's just out[i+1] - prev_rax
    # do simple: sum = out[i+1] - rax (since out[i+1] = rax+a[i]+a[i+1])
    movq 8(%rdx), %r10      # out[i+1]
    sub %rax, %r10          # r10 = a[i]+a[i+1]
    add %r10, %rax          # new running sum

    add $16, %rsi
    add $16, %rdx
    dec %rcx
    jnz .L_vector_loop

.L_tail:
    # remaining count = (n-1) & 1
    test $1, %rdi
    jz .L_done

    mov (%rsi), %r8
    add %rax, %r8
    mov %r8, (%rdx)
    # rax update optional (not used later)

.L_done:
    ret
