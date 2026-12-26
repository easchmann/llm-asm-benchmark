# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, result -> xmm0
# Uses AVX (256-bit, no FMA). No calls, no callee-saved registers touched.

        .text
        .globl dot
        .type  dot, @function
dot:
        # rax = n & -4  (count of elements handled by the vector loop)
        movq   %rdi, %rax
        andq   $-4, %rax

        # vector accumulator
        vpxor  %ymm0, %ymm0, %ymm0

        # rcx = index i
        xorq   %rcx, %rcx
.Lvec:
        cmpq   %rax, %rcx
        jae    .Lreduce
        vmovupd (%rsi,%rcx,8), %ymm1
        vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rcx
        jmp     .Lvec

.Lreduce:
        # fold 4 lanes -> 2 lanes -> 1 lane
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1     # xmm1 = high lane of xmm0
        vaddsd  %xmm1, %xmm0, %xmm0

        # scalar tail: i from rax while i < n
        movq   %rdi, %rcx                 # n
        subq   %rax, %rcx                 # tail count = n - (n & -4)
        leaq   (%rsi,%rax,8), %rsi        # x + tail start
        leaq   (%rdx,%rax,8), %rdx        # y + tail start
        xorq   %r8, %r8                   # j = 0
.Ltail:
        cmpq   %rcx, %r8
        jae    .Ldone
        vmovsd (%rsi,%r8,8), %xmm1
        vmulsd (%rdx,%r8,8), %xmm1, %xmm1
        vaddsd %xmm1, %xmm0, %xmm0
        incq   %r8
        jmp    .Ltail

.Ldone:
        vzeroupper
        ret
        .size dot, .-dot
