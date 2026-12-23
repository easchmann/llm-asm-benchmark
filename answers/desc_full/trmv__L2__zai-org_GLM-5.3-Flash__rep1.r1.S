# void trmv(long n, const double *L, const double *x, double *y)
# y = L x, where L is lower triangular (row-major), only j <= i used.
# ABI: %rdi = n, %rsi = L, %rdx = x, %rcx = y
# Uses AVX (256-bit), no AVX-512, no calls.

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    lea     (%rsi), %r10            # %r10 = base of current row of L (row i = L + i*n)
    mov     $1, %r11                # %r11 = i+1 = number of valid elements in current row

row_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator (4 doubles)
    vxorpd  %xmm4, %xmm4, %xmm4     # scalar accumulator for the tail
    xor     %eax, %eax              # %rax = byte offset within row (j*8)
    mov     %r11, %r8               # %r8 = remaining elements to process

vloop:
    cmp     $4, %r8
    jb      tail
    vmovupd (%r10,%rax,1), %ymm1    # L[i][j..j+3]
    vmovupd (%rdx,%rax,1), %ymm2    # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %rax
    sub     $4, %r8
    jnz     vloop
    jmp     hsum

tail:
    test    %r8, %r8
    jz      hsum
tloop:
    vmovsd  (%r10,%rax,1), %xmm1    # L[i][j]
    vmulsd  (%rdx,%rax,1), %xmm1, %xmm1   # L[i][j] * x[j]
    addsd   %xmm1, %xmm4
    add     $8, %rax
    dec     %r8
    jnz     tloop

hsum:
    # horizontal reduction of %ymm0 (4 lanes) into %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # add lanes 2,3 into lanes 0,1
    vunpckhpd %xmm0, %xmm0, %xmm1   # %xmm1 = high lane of %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    # add scalar tail accumulator and store y[i]
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    add     $8, %rcx                # advance y

    # next row base = current row base + n*8 bytes
    lea     (%r10,%rdi,8), %r10

    inc     %r11                    # row length grows with i
    cmp     %rdi, %r11
    jbe     row_loop

    ret
    .size trmv, .-trmv
