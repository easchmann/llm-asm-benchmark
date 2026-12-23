# void trmv(long n, const double *L, const double *x, double *y)
# y = L x, where L is n x n lower-triangular, row-major, diagonal included.
# Entries above the diagonal (j > i) are ignored.
#
# GNU as, AT&T syntax, System V AMD64 ABI.
# Uses AVX (128/256-bit), no FMA, no AVX-512, no calls.
#
# Arguments:
#   rdi = n
#   rsi = L
#   rdx = x
#   rcx = y
#
# For each row i: y[i] = sum_{j=0..i} L[i*n+j] * x[j]
# Row i is processed by a 4-wide AVX dot product over the first
# floor((i+1)/4)*4 elements, followed by a scalar loop for the
# remaining 0..3 elements.

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    xor     %r8d, %r8d              # i = 0            (rcx already = y)

.Lrow:
    vxorpd  %xmm0, %xmm0, %xmm0     # accumulator = 0.0 (zeroes all 256 bits)
    xor     %r10d, %r10d            # j = 0
    lea     1(%r8), %r11            # k = i + 1  (number of elements in row prefix)
    mov     %r11, %rax
    and     $-4, %rax               # vector element count = k & ~3
    test    %rax, %rax
    je      .Ltail

.Lvec:
    vmovupd (%rsi,%r10,8), %ymm1    # L[i][j .. j+3]
    vmovupd (%rdx,%r10,8), %ymm2    # x[j .. j+3]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r10
    cmp     %rax, %r10
    jb      .Lvec

    # horizontal reduction of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # lanes: [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0     # lanes: [a0+a1, a2+a3] (source order symmetric)
    vhaddpd %xmm0, %xmm0, %xmm0     # lane 0 = total sum
    vzeroupper

.Ltail:
    vxorpd  %xmm1, %xmm1, %xmm1     # scalar tail accumulator
.Ltailloop:
    cmp     %r11, %r10
    jae     .Lstore
    vmovsd  (%rsi,%r10,8), %xmm2    # L[i][j]
    vmulsd  (%rdx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    inc     %r10
    jmp     .Ltailloop

.Lstore:
    vaddsd  %xmm1, %xmm0, %xmm0     # vector part + scalar part
    vmovsd  %xmm0, (%rcx)           # y[i] = result
    add     $8, %rcx                # advance y
    lea     (%rsi,%rdi,8), %rsi     # advance L to next row (+= n doubles)
    inc     %r8
    cmp     %rdi, %r8
    jb      .Lrow

    vzeroupper
    ret
    .size trmv, .-trmv
