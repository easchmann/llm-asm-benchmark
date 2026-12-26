# void trmv(long n, const double *L, const double *x, double *y)
# Arguments: rdi = n, rsi = L, rdx = x, rcx = y
# Computes y[i] = sum_{j=0..i} L[i*n+j] * x[j]

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        xorq    %r8, %r8                 # i = 0
        leaq    (,%rdi,8), %r10          # row stride in bytes
.Lrow:
        leaq    1(%r8), %r11             # len = i + 1
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xorq    %rax, %rax               # j = 0

        # 8-wide loop
        leaq    8(%rax), %r9
        cmpq    %r11, %r9
        jg      .Lv4
.Lv8:
        vmovupd (%rsi,%rax,8), %ymm2
        vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%rsi,%rax,8), %ymm3
        vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rax
        leaq    8(%rax), %r9
        cmpq    %r11, %r9
        jle     .Lv8

.Lv4:
        # one possible 4-wide step
        leaq    4(%rax), %r9
        cmpq    %r11, %r9
        jg      .Lreduce
        vmovupd (%rsi,%rax,8), %ymm2
        vmulpd  (%rdx,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %rax

.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        # scalar tail
        cmpq    %r11, %rax
        jge     .Lstore
.Ls1:
        vmovsd  (%rsi,%rax,8), %xmm2
        vmulsd  (%rdx,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rax
        cmpq    %r11, %rax
        jl      .Ls1

.Lstore:
        vmovsd  %xmm0, (%rcx,%r8,8)
        addq    %r10, %rsi               # next row
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Lrow

        vzeroupper
        ret
        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
