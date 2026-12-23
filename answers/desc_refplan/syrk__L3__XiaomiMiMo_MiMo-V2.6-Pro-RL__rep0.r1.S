#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
#
#   C(i,j) <- beta * C(i,j) + alpha * sum_{k=0}^{m-1} A(i,k) * A(j,k)   , 0 <= j <= i
#   entries with j > i are never read or written
#
# System V AMD64 ABI:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Register use (leaf function, only callee-saved rbx/rbp used and restored):
#   rdi = n        (constant)
#   rsi = m        (constant)
#   rdx = C base   (constant)
#   rcx = A base   (constant)
#   xmm0 = alpha   (constant)
#   xmm1 = beta    (constant)
#   rbp  = vlen = 4*floor(m/4)    (length of the vector dot product)
#   rbx  = i
#   r8   = &C[i][0]
#   r9   = &A[i][0]
#   r10  = &A[j][0]
#   rax  = j
#   r11  = k
#   ymm2 = 4-lane dot product accumulator
#
        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4,,15
syrk:
        pushq   %rbp
        pushq   %rbx

        movq    %rsi, %rbp
        andq    $-4, %rbp               # vlen = 4*floor(m/4)

        movq    %rdx, %r8               # C row pointer  = C
        movq    %rcx, %r9               # A row i pointer = A
        xorl    %ebx, %ebx              # i = 0

        testq   %rdi, %rdi              # n <= 0 : nothing to do
        jle     .Ldone

        .p2align 4
.Li:                                    # ---- for i = 0 .. n-1
        movq    %rcx, %r10              # A row j pointer = A
        xorl    %eax, %eax              # j = 0

        .p2align 4
.Lj:                                    # ---- for j = 0 .. i
        vpxor   %ymm2, %ymm2, %ymm2     # acc = 0
        xorl    %r11d, %r11d            # k = 0

        testq   %rbp, %rbp
        je      .Ltail                  # m < 4 : no vector iterations

        .p2align 4
.Lvec:                                  # ---- k += 4 : vector dot product
        vmovupd (%r9,%r11,8), %ymm3     # A(i, k..k+3)
        vmulpd  (%r10,%r11,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %r11
        cmpq    %rbp, %r11
        jb      .Lvec

.Ltail:                                 # ---- scalar tail k = vlen .. m-1
        cmpq    %rsi, %r11
        jae     .Lsum
        .p2align 4
.Lsca:
        vmovsd  (%r9,%r11,8), %xmm3
        vmulsd  (%r10,%r11,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $1, %r11
        cmpq    %rsi, %r11
        jb      .Lsca

.Lsum:                                  # ---- horizontal sum: [a,b,c,d] -> a+b+c+d
        vhaddpd %ymm2, %ymm2, %ymm3     # [a+b, a+b, c+d, c+d]
        vextractf128 $1, %ymm3, %xmm4   # [c+d, c+d]
        vaddsd  %xmm4, %xmm3, %xmm3     # d = (a+b) + (c+d)

        vmulsd  %xmm0, %xmm3, %xmm3     # alpha * d
        vmovsd  (%r8,%rax,8), %xmm4     # C(i, j)
        vmulsd  %xmm1, %xmm4, %xmm4     # beta * C(i, j)
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%r8,%rax,8)     # store C(i, j)

        # ---- next j
        leaq    (%r10,%rsi,8), %r10     # A row j+1
        addq    $1, %rax
        cmpq    %rbx, %rax              # continue while j <= i
        jbe     .Lj

        # ---- next i
        addq    $1, %rbx
        leaq    (%r8,%rdi,8), %r8       # next C row   (stride n doubles)
        leaq    (%r9,%rsi,8), %r9       # next A row i (stride m doubles)
        cmpq    %rdi, %rbx              # continue while i < n
        jb      .Li

.Ldone:
        vzeroupper
        popq    %rbx
        popq    %rbp
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
