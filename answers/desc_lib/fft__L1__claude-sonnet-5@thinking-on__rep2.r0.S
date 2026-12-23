    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#
# Computes, for each k in [0, n):
#   y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
# where w(m) = tw[m] for 0 <= m < n/2, and -tw[m - n/2] for n/2 <= m < n
# (and w(0) = 1 when n == 1, since tw has no elements in that case).
#
# n is guaranteed to be a power of two, so (j*k) mod n == (j*k) & (n-1).

fft:
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8          # r8  = n
    mov     %rsi, %r9          # r9  = tw
    mov     %rdx, %r10         # r10 = x
    mov     %rcx, %r11         # r11 = y

    cmp     $1, %r8
    jne     .Lgeneral

    # ---- special case n == 1 : y[0] = x[0] * 1 ----
    movsd   (%r10), %xmm0
    movsd   8(%r10), %xmm1
    movsd   %xmm0, (%r11)
    movsd   %xmm1, 8(%r11)
    jmp     .Ldone

.Lgeneral:
    lea     -1(%r8), %r12      # r12 = mask = n - 1
    mov     %r8, %r13
    shr     $1, %r13           # r13 = half = n / 2

    xor     %r14, %r14         # k = 0
.Lk_loop:
    cmp     %r8, %r14
    jge     .Ldone

    pxor    %xmm0, %xmm0       # accR = 0
    pxor    %xmm1, %xmm1       # accI = 0

    xor     %r15, %r15         # j = 0
.Lj_loop:
    cmp     %r8, %r15
    jge     .Lj_done

    # idx = (j*k) & mask
    mov     %r15, %rax
    imul    %r14, %rax
    and     %r12, %rax         # rax = idx

    cmp     %r13, %rax
    jl      .Llow

    # idx >= half : m = idx - half ; wr = -tw[2m] ; wi = -tw[2m+1]
    sub     %r13, %rax         # rax = m
    shl     $4, %rax           # byte offset = m*16
    lea     (%r9,%rax), %rcx
    movsd   (%rcx), %xmm2      # tw[2m]
    movsd   8(%rcx), %xmm3     # tw[2m+1]
    pxor    %xmm4, %xmm4
    subsd   %xmm2, %xmm4       # xmm4 = -tw[2m]
    movapd  %xmm4, %xmm2       # wr
    pxor    %xmm4, %xmm4
    subsd   %xmm3, %xmm4       # xmm4 = -tw[2m+1]
    movapd  %xmm4, %xmm3       # wi
    jmp     .Lwdone

.Llow:
    shl     $4, %rax           # byte offset = idx*16
    lea     (%r9,%rax), %rcx
    movsd   (%rcx), %xmm2       # wr = tw[2*idx]
    movsd   8(%rcx), %xmm3      # wi = tw[2*idx+1]

.Lwdone:
    # load x[j]
    mov     %r15, %rax
    shl     $4, %rax
    lea     (%r10,%rax), %rcx
    movsd   (%rcx), %xmm5       # xr
    movsd   8(%rcx), %xmm6      # xi

    # accR += xr*wr - xi*wi
    movapd  %xmm5, %xmm7
    mulsd   %xmm2, %xmm7        # xr*wr
    movapd  %xmm6, %xmm8
    mulsd   %xmm3, %xmm8        # xi*wi
    subsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm0

    # accI += xr*wi + xi*wr
    movapd  %xmm5, %xmm7
    mulsd   %xmm3, %xmm7        # xr*wi
    movapd  %xmm6, %xmm8
    mulsd   %xmm2, %xmm8        # xi*wr
    addsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm1

    inc     %r15
    jmp     .Lj_loop

.Lj_done:
    mov     %r14, %rax
    shl     $4, %rax
    lea     (%r11,%rax), %rcx
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)

    inc     %r14
    jmp     .Lk_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size fft, . - fft
