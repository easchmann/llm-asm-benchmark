    .globl trmv
    .type trmv, @function

trmv:
    testq %rdi, %rdi
    jle .Ldone

    /* %rdi = n, %rsi = L, %rdx = x, %rcx = y */
    movq %rdi, %r9          /* r9 = n (loop bound) */
    xorl %r8d, %r8d         /* r8 = i = 0 */
    movq %rcx, %r12         /* r12 = y pointer (we'll advance this) */

.Louter:
    /* i is in r8, L row start in rsi, x in rdx, y[i] target in r12 */

    /* r10 = i + 1 */
    movq %r8, %r10
    addq $1, %r10

    /* r11 = r10 & ~3 (round down to multiple of 4) */
    movq %r10, %r11
    andq $-4, %r11

    /* Vector part: j = 0, 4, ..., r11-4 */
    xorl %eax, %eax         /* rax = j = 0 */
    vzeroall                /* ymm0 = 0 */

    cmpq %r11, %rax
    jge .Lvec_end

.Lvec:
    vmovapd (%rsi, %rax, 8), %ymm1
    vmovapd (%rdx, %rax, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addl $4, %eax
    cmpq %r11, %rax
    jl .Lvec

.Lvec_end:
    /* Reduce ymm0 to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vshufpd $1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm0, %xmm0

    /* Scalar tail: j = r11, ..., i */
    movl %r11d, %eax
    cmpl %r8d, %eax
    jg .Lscalar_end

.Lscalar:
    vmovsd (%rsi, %rax, 8), %xmm2
    vmulsd (%rdx, %rax, 8), %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incl %eax
    cmpl %r8d, %eax
    jle .Lscalar

.Lscalar_end:
    vmovsd %xmm0, (%r12)

    /* Advance pointers */
    addq $8, %r12
    leaq (%rdi, %rdi, 8), %rax   /* rax = 9*n */
    leaq -1(%rax), %rax          /* rax = 8*n - 1? No, let's fix this */
    
    /* Let me recalculate: we want 8*n bytes */
    /* leaq (%rdi, %rdi, 7), %rax  -> 8*n */
    leaq (%rdi, %rdi, 7), %rax   /* rax = 8*n */
    addq %rax, %rsi

    incl %r8d
    cmpl %r9d, %r8d
    jl .Louter

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
