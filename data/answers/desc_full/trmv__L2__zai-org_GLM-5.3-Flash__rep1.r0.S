# void trmv(long n, const double *L, const double *x, double *y)
# y = L x, where L is lower triangular (row-major), only j <= i used.
# ABI: rdi = n, rsi = L, rdx = x, rcx = y
# Uses AVX (256-bit), no AVX-512, no calls.

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    # r10 = pointer to start of current row of L (row i base = L + i*n)
    lea     r10, [rsi]
    # r11 = i+1 = number of valid elements in current row (rows 0..n-1)
    mov     r11, 1

row_loop:
    # zero accumulators
    vxorpd  ymm0, ymm0, ymm0        # vector accumulator (4 doubles)
    vxorpd  xmm4, xmm4, xmm4        # scalar accumulator for the tail
    xor     eax, eax                # rax = byte offset within row (j*8)
    mov     r8, r11                 # r8 = remaining elements to process

vloop:
    cmp     r8, 4
    jb      tail
    vmovupd ymm1, [r10+rax]         # L[i][j..j+3]
    vmovupd ymm2, [rdx+rax]         # x[j..j+3]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     rax, 32
    sub     r8, 4
    jnz     vloop
    jmp     hsum

tail:
    test    r8, r8
    jz      hsum
tloop:
    vmovsd  xmm1, [r10+rax]         # L[i][j]
    vmulsd  xmm1, xmm1, [rdx+rax]   # L[i][j] * x[j]
    addsd   xmm4, xmm1
    add     rax, 8
    dec     r8
    jnz     tloop

hsum:
    # horizontal reduction of ymm0 (4 lanes) into xmm0
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1        # add lanes 2,3 into lanes 0,1
    vunpckhpd xmm1, xmm0, xmm0      # xmm1 = high lane of xmm0
    vaddsd  xmm0, xmm0, xmm1
    # add scalar tail accumulator and store y[i]
    vaddsd  xmm0, xmm0, xmm4
    vmovsd  [rcx], xmm0
    add     rcx, 8                  # advance y

    # advance row base pointer: next row base = current + n*8 + 8
    lea     r10, [r10+rdi*8]
    add     r10, 8

    inc     r11                     # row length grows with i
    cmp     r11, rdi
    jbe     row_loop

    ret
    .size trmv, .-trmv
