    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
#
# y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
# w(m) = tw[m]            for 0 <= m < n/2
# w(m) = -tw[m - n/2]     for n/2 <= m < n
# n == 1: w(0) = 1

fft:
    cmp     $1, %rdi
    jne     .Lgeneral
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%rcx)
    ret

.Lgeneral:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    mov     %rdi, %r15          # r15 = n
    mov     %rdi, %r8
    shr     $1, %r8             # r8  = n/2
    mov     %rsi, %r12          # r12 = tw
    mov     %rdx, %r13          # r13 = x
    mov     %rcx, %r14          # r14 = y
    xor     %r10d, %r10d        # r10 = k

.Lk:
    cmp     %r15, %r10
    jae     .Ldone

    pxor    %xmm0, %xmm0        # acc re
    pxor    %xmm1, %xmm1        # acc im
    xor     %eax, %eax          # rax = idx = j*k mod n
    xor     %r11d, %r11d        # r11 = j
    mov     %r13, %rbp          # rbp = &x[j]

.Lj:
    cmp     %r8, %rax
    jae     .Lneg

    # w = tw[idx]
    mov     %rax, %rbx
    shl     $4, %rbx
    movsd   (%r12,%rbx), %xmm2  # wr
    movsd   8(%r12,%rbx), %xmm3 # wi
    jmp     .Lmul

.Lneg:
    # w = -tw[idx - n/2]
    mov     %rax, %rbx
    sub     %r8, %rbx
    shl     $4, %rbx
    movsd   (%r12,%rbx), %xmm2
    movsd   8(%r12,%rbx), %xmm3
    xorpd   %xmm6, %xmm6
    subsd   %xmm2, %xmm6
    movapd  %xmm6, %xmm2        # wr = -wr
    xorpd   %xmm6, %xmm6
    subsd   %xmm3, %xmm6
    movapd  %xmm6, %xmm3        # wi = -wi

.Lmul:
    movsd   (%rbp), %xmm4       # xr
    movsd   8(%rbp), %xmm5      # xi

    # re = xr*wr - xi*wi
    movapd  %xmm4, %xmm6
    mulsd   %xmm2, %xmm6        # xr*wr
    movapd  %xmm5, %xmm7
    mulsd   %xmm3, %xmm7        # xi*wi
    subsd   %xmm7, %xmm6        # product re

    # im = xr*wi + xi*wr
    mulsd   %xmm3, %xmm4        # xr*wi
    mulsd   %xmm2, %xmm5        # xi*wr
    addsd   %xmm5, %xmm4        # product im

    addsd   %xmm6, %xmm0
    addsd   %xmm4, %xmm1

    # advance: idx = (idx + k) mod n
    add     $16, %rbp
    add     %r10, %rax
    cmp     %r15, %rax
    jb      1f
    sub     %r15, %rax
1:
    inc     %r11
    cmp     %r15, %r11
    jb      .Lj

    # y[k] = acc
    mov     %r10, %rbx
    shl     $4, %rbx
    movsd   %xmm0, (%r14,%rbx)
    movsd   %xmm1, 8(%r14,%rbx)

    inc     %r10
    jmp     .Lk

.Ldone:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   fft, .-fft

    .section .note.GNU-stack,"",@progbits
