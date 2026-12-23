    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y
#   y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]

trmv:
    test    %rdi, %rdi
    jle     .Ldone

    mov     %rsi, %r9           # r9 = pointer to current row L[i][0]
    xor     %r8d, %r8d          # r8 = i

.Lrow:
    lea     1(%r8), %r10        # r10 = count = i + 1 (elements in this row)
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0
    xor     %r11d, %r11d        # r11 = j = 0

    mov     %r10, %rax
    and     $-4, %rax           # rax = count rounded down to multiple of 4
    jz      .Ltail              # fewer than 4 elements: scalar only

.Lvec:                          # process 4 columns at a time
    vmovupd (%r9,%r11,8), %ymm1
    vmovupd (%rdx,%r11,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %r11
    cmp     %rax, %r11
    jb      .Lvec

    # horizontal sum of ymm0 into low double of xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmp     %r10, %r11
    jae     .Lstore             # count was a multiple of 4: no tail

.Ltail:                         # scalar loop for remaining j < count
    vmovsd  (%r9,%r11,8), %xmm1
    vmulsd  (%rdx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r11
    cmp     %r10, %r11
    jb      .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8) # y[i] = result
    lea     (%r9,%rdi,8), %r9   # advance row pointer by n doubles
    inc     %r8
    cmp     %rdi, %r8
    jb      .Lrow

    vzeroupper
.Ldone:
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
