# void fft(long n, const double *tw, const double *x, double *y)
# Computes y[k] = sum_j x[j] * w(j*k mod n), where
#   w(m) = tw[m]          for 0 <= m < n/2
#   w(m) = -tw[m - n/2]   for n/2 <= m < n
#   w(0) = 1 when n == 1
#
# Arguments (System V AMD64):
#   rdi = n, rsi = tw, rdx = x, rcx = y
#
# Register use:
#   rdi  n
#   rsi  tw base
#   rdx  x base
#   rcx  y base
#   r8   n-1 (mask, since n is a power of 2)
#   r9   n/2 (half)
#   r10  k
#   r11  j
#   rbx  m = (j*k) mod n, maintained incrementally
#   r12  byte offset into tw (scratch)
#   rax  byte offset into x / y (scratch)
#   xmm0 / xmm1  accumulator (real / imag) for y[k]
#   xmm2 / xmm3  x[j] (real / imag)
#   xmm4 / xmm5  w (real / imag)
#   xmm6 / xmm7  scratch

        .text
        .globl  fft
        .type   fft, @function

fft:
        cmp     $1, %rdi
        jne     .Lgeneral

        # n == 1: y[0] = x[0] (w(0) = 1)
        movsd   (%rdx), %xmm0
        movsd   8(%rdx), %xmm1
        movsd   %xmm0, (%rcx)
        movsd   %xmm1, 8(%rcx)
        ret

.Lgeneral:
        push    %rbx
        push    %r12

        lea     -1(%rdi), %r8           # mask = n - 1
        mov     %rdi, %r9
        shr     $1, %r9                 # half = n / 2
        xor     %r10d, %r10d            # k = 0

.Lk_loop:
        cmp     %rdi, %r10
        jae     .Ldone

        xorpd   %xmm0, %xmm0            # acc_re = 0
        xorpd   %xmm1, %xmm1            # acc_im = 0
        xor     %r11d, %r11d            # j = 0
        xor     %ebx, %ebx              # m = 0  (= j*k mod n)

.Lj_loop:
        cmp     %rdi, %r11
        jae     .Lj_done

        # load x[j]
        mov     %r11, %rax
        shl     $4, %rax
        movsd   (%rdx,%rax), %xmm2      # a = Re x[j]
        movsd   8(%rdx,%rax), %xmm3     # b = Im x[j]

        # load w(m)
        cmp     %r9, %rbx
        jae     .Lneg

        mov     %rbx, %r12
        shl     $4, %r12
        movsd   (%rsi,%r12), %xmm4      # c = Re tw[m]
        movsd   8(%rsi,%r12), %xmm5     # d = Im tw[m]
        jmp     .Lmul

.Lneg:
        mov     %rbx, %r12
        sub     %r9, %r12               # m - n/2
        shl     $4, %r12
        movsd   (%rsi,%r12), %xmm4
        movsd   8(%rsi,%r12), %xmm5
        # negate w
        xorpd   %xmm6, %xmm6
        subsd   %xmm4, %xmm6
        movapd  %xmm6, %xmm4
        xorpd   %xmm6, %xmm6
        subsd   %xmm5, %xmm6
        movapd  %xmm6, %xmm5

.Lmul:
        # (a + ib)(c + id) = (ac - bd) + i(ad + bc)
        movapd  %xmm2, %xmm6
        mulsd   %xmm4, %xmm6            # ac
        movapd  %xmm3, %xmm7
        mulsd   %xmm5, %xmm7            # bd
        subsd   %xmm7, %xmm6            # re = ac - bd

        mulsd   %xmm5, %xmm2            # ad
        mulsd   %xmm4, %xmm3            # bc
        addsd   %xmm3, %xmm2            # im = ad + bc

        addsd   %xmm6, %xmm0            # acc_re += re
        addsd   %xmm2, %xmm1            # acc_im += im

        # m = (m + k) mod n
        add     %r10, %rbx
        and     %r8, %rbx

        inc     %r11
        jmp     .Lj_loop

.Lj_done:
        mov     %r10, %rax
        shl     $4, %rax
        movsd   %xmm0, (%rcx,%rax)      # y[k].re
        movsd   %xmm1, 8(%rcx,%rax)     # y[k].im

        inc     %r10
        jmp     .Lk_loop

.Ldone:
        pop     %r12
        pop     %rbx
        ret

        .size   fft, .-fft

        .section .note.GNU-stack,"",@progbits
