        .text
        .globl  trmv
        .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
trmv:
        xorq    %r8, %r8            # i = 0
.Louter:
        cmpq    %rdi, %r8
        jge     .Ldone

        # row pointer = L + i*n (elements), in bytes
        movq    %r8, %r9
        imulq   %rdi, %r9           # r9 = i*n
        leaq    (%rsi,%r9,8), %r10  # r10 = &L[i*n]

        # count = i + 1 (number of valid j's: 0..i)
        leaq    1(%r8), %rax
        movq    %rax, %r9
        andq    $-4, %r9            # r9 = vector-processable count (multiple of 4)

        xorq    %r11, %r11
        vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator

.Lvecloop:
        cmpq    %r9, %r11
        jge     .Lvecdone
        vmovupd (%r10,%r11,8), %ymm2   # L[i*n+j .. j+3]
        vmovupd (%rdx,%r11,8), %ymm3   # x[j .. j+3]
        vmulpd  %ymm2, %ymm3, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $4, %r11
        jmp     .Lvecloop
.Lvecdone:
        # horizontal reduce ymm1 (4 doubles) into xmm1[0]
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1

.Lscalar:
        cmpq    %rax, %r11
        jge     .Lstore
        movsd   (%r10,%r11,8), %xmm2
        movsd   (%rdx,%r11,8), %xmm3
        mulsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm1
        incq    %r11
        jmp     .Lscalar

.Lstore:
        movsd   %xmm1, (%rcx,%r8,8)
        incq    %r8
        jmp     .Louter

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv
