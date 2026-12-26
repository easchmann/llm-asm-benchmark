# void trmv(long n, const double *L, const double *x, double *y)
# y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]   (L row-major, lower triangle used)
# GNU assembler, AT&T syntax, x86-64 System V, AVX/AVX2 only.

    .text
    .globl trmv
    .type trmv, @function
trmv:
    # SysV args: rdi = n, rsi = L, rdx = x, rcx = y
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq   %rdi, %r8          # r8  = n
    movq   %rsi, %r9          # r9  = L (base)
    movq   %rdx, %r10         # r10 = x (base)
    movq   %rcx, %r11         # r11 = y (base)
    movq   %r9,  %r13         # r13 = current row pointer of L
    xorl   %r12d, %r12d       # i = 0

.Louter_loop:
    cmpq   %r8, %r12          # i >= n ?
    jge    .Ldone

    leaq   1(%r12), %r14      # r14 = count = i + 1 elements to process
    xorl   %ebx, %ebx         # j = 0
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator A (4 doubles)
    vxorpd %ymm1, %ymm1, %ymm1   # accumulator B (4 doubles)

    movq   %r14, %rax         # rax = remaining elements

    # main loop: 8 doubles per iteration (two independent accumulators)
.Lvec8:
    cmpq   $8, %rax
    jl     .Lvec4
    vmovupd (%r13,%rbx,8), %ymm2
    vmulpd  (%r10,%rbx,8), %ymm2, %ymm2
    vmovupd 32(%r13,%rbx,8), %ymm3
    vmulpd  32(%r10,%rbx,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %rbx
    subq    $8, %rax
    jmp     .Lvec8

    # 4 doubles per iteration
.Lvec4:
    cmpq   $4, %rax
    jl     .Ltail
    vmovupd (%r13,%rbx,8), %ymm2
    vmulpd  (%r10,%rbx,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rbx
    subq    $4, %rax
    jmp     .Lvec4

    # scalar tail: 0..3 remaining elements
.Ltail:
    testq  %rax, %rax
    jle    .Lstore
    vmovsd (%r13,%rbx,8), %xmm2
    vmulsd (%r10,%rbx,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq   %rbx
    decq   %rax
    jmp    .Ltail

.Lstore:
    # horizontal sum: ymm0 += ymm1, then reduce to scalar
    vaddpd        %ymm1, %ymm0, %ymm0
    vextractf128  $1, %ymm0, %xmm1
    vaddpd        %xmm1, %xmm0, %xmm0
    vshufpd       $1, %xmm0, %xmm0, %xmm1
    vaddsd        %xmm1, %xmm0, %xmm0
    leaq   (%r11,%r12,8), %rax        # &y[i]
    vmovsd %xmm0, (%rax)

    # advance row pointer by n doubles and increment i
    leaq   (%r13,%r8,8), %r13
    incq   %r12
    jmp    .Louter_loop

.Ldone:
    vzeroupper
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    ret
    .size trmv, .-trmv
