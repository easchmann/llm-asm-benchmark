/* prefix_sum: Compute prefix sums of an array of longs.
   n = rdi, a = rsi, out = rdx */
.text
.globl prefix_sum
prefix_sum:
    xor %r8, %r8               /* carry = 0 */
    xor %rcx, %rcx             /* i = 0 */

    mov %rdi, %rax
    shr $1, %rax               /* number of 2-element blocks */
    je .remainder              /* if zero, skip to remaining single element */

.loop_pairs:
    /* Load a[i] and a[i+1] into xmm0: xmm0 = [a[i+1], a[i]] */
    movdqu (%rsi,%rcx,8), %xmm0

    /* Compute prefix sum inside the pair: p0 = a[i], p1 = a[i]+a[i+1] */
    movdqa %xmm0, %xmm1
    psrldq $8, %xmm1           /* xmm1 = [0, a[i]] */
    paddq %xmm1, %xmm0          /* xmm0 = [a[i], a[i]+a[i+1]] */

    /* Add carry to both elements: xmm0 += [carry, carry] */
    movq %r8, %xmm2
    punpcklqdq %xmm2, %xmm2    /* xmm2 = [carry, carry] */
    paddq %xmm2, %xmm0

    /* Store the pair */
    movdqu %xmm0, (%rdx,%rcx,8)

    /* Extract new carry from the high element (prefix sum after the pair) */
    movdqa %xmm0, %xmm2
    punpckhqdq %xmm2, %xmm2    /* xmm2 = [high, high] */
    movq %xmm2, %r8

    add $2, %rcx               /* advance index */
    dec %rax
    jne .loop_pairs

.remainder:
    /* If n is odd, process the last single element */
    test $1, %rdi
    jz .done
    mov (%rsi,%rcx,8), %r9     /* a[rcx] (rcx = n-1) */
    add %r8, %r9               /* add carry */
    mov %r9, (%rdx,%rcx,8)

.done:
    ret
