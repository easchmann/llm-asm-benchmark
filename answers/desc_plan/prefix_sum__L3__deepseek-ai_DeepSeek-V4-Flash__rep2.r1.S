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
    movdqa %xmm1, %xmm5    # keep original copy for sum later

    # compute prefix within vector:
    movdqa %xmm1, %xmm2
    psrldq $8, %xmm2        # xmm2 = [0, a[i]]
    paddq %xmm2, %xmm1      # xmm1 = [a[i], a[i+1]+a[i]]

    # broadcast rax
    movq %rax, %xmm0
    punpcklqdq %xmm0, %xmm0
    paddq %xmm0, %xmm1      # add running sum

    movdqu %xmm1, (%rdx)    # store out[i], out[i+1]

    # update rax += a[i] + a[i+1]
    movdqa %xmm5, %xmm6
    psrldq $8, %xmm6        # xmm6 = [0, a[i]]
    paddq %xmm6, %xmm5      # xmm5 = [a[i], a[i]+a[i+1]]
    movq %xmm5, %r8         # r8 = a[i]+a[i+1] (low 64-bit after psrldq is a[i]+a[i+1])
    # Actually after paddq, low 64-bit = a[i], high = a[i]+a[i+1]
    # We want the high 64-bit. Get it with pshufd or just add low+high.
    # Simpler: sum = (low) + (high) = (a[i]) + (a[i]+a[i+1]) = 2*a[i]+a[i+1] — not needed.
    # Use movq to get high part:
    movdqa %xmm5, %xmm7
    psrldq $8, %xmm7        # xmm7 = [0, a[i]+a[i+1]]
    movq %xmm7, %r9         # r9 = a[i]+a[i+1]
    add %r9, %rax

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
