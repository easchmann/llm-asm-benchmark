    .globl trmv
    .type trmv, @function

trmv:
    testq $0, %rdi
    jle .Ldone

    /* %rdi = n, %rsi = L, %rdx = x, %rcx = y */
    movq %rdi, %r9          /* r9 = n (loop bound) */
    xorl %r8d, %r8d         /* r8 = i = 0 */
    movq %rcx, %r12         /* r12 = y pointer (we'll advance this) */

.Louter:
    /* i is in r8, L row start in rsi, x in rdx, y[i] target in r12 */

    /* r10 = i + 1 */
    leaq %r8, %r10
    incl %r10d

    /* r11 = r10 & ~3 (round down to multiple of 4) */
    movq %r10, %r11
    andq $-4, %r11

    /* Vector part: j = 0, 4, ..., r11-4 */
    xorl %eax, %eax         /* rax = j = 0 */
    vzeroall %ymm0          /* ymm0 = 0 */

    cmpl %r11d, %eax
    jge .Lvec_end

.Lvec:
    vmulpd YMMWORD PTR [%rsi + %rax*8], YMMWORD PTR [%rdx + %rax*8], %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addl $4, %eax
    cmpl %r11d, %eax
    jl .Lvec

.Lvec_end:
    /* Reduce ymm0 to scalar in xmm0 */
    vextractf128 %ymm0, %xmm1, 1
    vaddpd %xmm0, %xmm1, %xmm0
    vshufpd $1, %xmm0, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0

    /* Scalar tail: j = r11, ..., i */
    movl %r11d, %eax
    cmpl %r8d, %eax
    jg .Lscalar_end

.Lscalar:
    vmulsd QWORD PTR [%rsi + %rax*8], QWORD PTR [%rdx + %rax*8], %xmm2
    vaddsd %xmm0, %xmm2, %xmm0
    incl %eax
    cmpl %r8d, %eax
    jle .Lscalar

.Lscalar_end:
    vmovsd %xmm0, QWORD PTR [%r12]

    /* Advance pointers */
    addq $8, %r12
    leaq (%rdi*8), %rax
    addq %rax, %rsi

    incl %r8d
    cmpl %r9d, %r8d
    jl .Louter

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
