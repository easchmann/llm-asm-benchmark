# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i*n+j] * x[j]   (lower triangular, row-major)
#
# System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y
# Uses AVX (256-bit) for the inner dot products, scalar tail for remainders.

    .text
    .globl  trmv
    .type   trmv, @function

trmv:
    push    %rbx
    push    %r12

    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r9           # r9  = pointer to current row of L (starts at L)
    mov     %rdx, %rbx          # rbx = x
    mov     %rcx, %r10          # r10 = y (write pointer)
    xor     %r8d, %r8d          # r8  = i = 0

.Lrow:
    lea     1(%r8), %r11        # r11 = m = i + 1  (elements to process this row)

    # Vector part: process floor(m/4)*4 elements with 4-wide AVX
    mov     %r11, %rcx
    and     $-4, %rcx           # rcx = k = m & ~3 (element count of vector part)
    shl     $3, %rcx            # rcx = k * 8 = byte length of vector part
    vxorpd  %ymm0, %ymm0, %ymm0 # ymm0 = vector accumulator
    xor     %eax, %eax          # rax = byte offset into row / x

.Lvec:
    cmp     %rcx, %rax
    jae     .Ltail
    vmovupd (%r9,%rax), %ymm1
    vmulpd  (%rbx,%rax), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %rax
    jmp     .Lvec

.Ltail:
    # Scalar part: remaining (m & 3) elements
    vxorpd  %xmm3, %xmm3, %xmm3     # xmm3 = scalar accumulator
    mov     %r11, %rax
    and     $3, %rax
    je      .Lreduce

    lea     (%r9,%rcx), %rsi        # rsi -> L row tail
    lea     (%rbx,%rcx), %rdi       # rdi -> x tail
.Lst:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdi), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    add     $8, %rsi
    add     $8, %rdi
    dec     %rax
    jne     .Lst

.Lreduce:
    # Horizontally reduce the 4 partial sums in ymm0 and add scalar part
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # [a0+a2, a1+a3]
    vpermilpd $1, %xmm0, %xmm1      # [a1+a3, a0+a2]
    vaddsd  %xmm1, %xmm0, %xmm0     # total vector sum in low lane
    vaddsd  %xmm3, %xmm0, %xmm0     # add scalar tail sum

    vmovsd  %xmm0, (%r10)           # y[i] = result
    add     $8, %r10                # advance y pointer
    lea     (%r9,%r12,8), %r9       # advance row pointer by n doubles
    inc     %r8                     # i++
    cmp     %r12, %r8
    jb      .Lrow

    vzeroupper
    pop     %r12
    pop     %rbx
    ret

    .size   trmv, .-trmv
