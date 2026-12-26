/* dot product: sum(i=0..n-1) x[i]*y[i] */
.text
.globl dot
.type dot, @function

dot:
    /* System V: rdi = n, rsi = x, rdx = y */
    xorps %xmm0, %xmm0          /* accumulator = 0 */
    
    /* Special case for n < 4 (scalar fallback) */
    cmp $4, %rdi
    jl .Lscalar

    /* Main loop: process 4 doubles at a time using SSE2 */
    mov %rdi, %r8                /* copy n */
    shr $2, %r8                  /* r8 = n/4 (number of 4-element iterations) */
    xor %ecx, %ecx               /* loop counter */

.Lsse_loop:
    movupd (%rsi,%rcx,8), %xmm1  /* load x[0..1] */
    movupd 16(%rsi,%rcx,8), %xmm2 /* load x[2..3] */
    movupd (%rdx,%rcx,8), %xmm3  /* load y[0..1] */
    movupd 16(%rdx,%rcx,8), %xmm4 /* load y[2..3] */
    
    mulpd %xmm3, %xmm1           /* x[0..1] * y[0..1] */
    mulpd %xmm4, %xmm2           /* x[2..3] * y[2..3] */
    addpd %xmm1, %xmm0
    addpd %xmm2, %xmm0

    add $4, %ecx                 /* advance by 4 doubles */
    cmp %r8d, %ecx
    jne .Lsse_loop

    /* Horizontal sum of %xmm0 (two doubles) */
    haddpd %xmm0, %xmm0          /* xmm0 = [a0+a1, a1+?] actually shuffle, we need better */
    /* Better: use pshufd + add */
    movapd %xmm0, %xmm1
    pshufd $0x4e, %xmm0, %xmm0   /* swap low/high 64-bit */
    addpd %xmm1, %xmm0           /* now low 64 contains sum of both */

    /* Handle remainder (n % 4) */
    mov %rdi, %rax
    and $3, %eax                 /* remainder 0-3 */
    test %rax, %rax
    jz .Ldone

    /* scalar tail for remainder */
    mov %rax, %rcx               /* rcx = remainder count */
    xor %r8d, %r8d               /* index */
.Ltail:
    movsd (%rsi,%r8,8), %xmm1    /* x[i] */
    movsd (%rdx,%r8,8), %xmm2    /* y[i] */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0           /* accumulate in low 64 of %xmm0 (which has the sum) */
    inc %r8
    dec %rcx
    jnz .Ltail

    jmp .Ldone

.Lscalar:
    /* scalar loop for n < 4 */
    xor %ecx, %ecx
.Lscalar_loop:
    movsd (%rsi,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    cmp %rdi, %rcx
    jl .Lscalar_loop

.Ldone:
    /* result in %xmm0 (the scalar sum) */
    ret

.size dot, .-dot
