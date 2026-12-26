# void fft(long n, const double *tw, const double *x, double *y)
# Direct DFT: y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
# w(m) = tw[m] for 0 <= m < n/2
# w(m) = -tw[m - n/2] for n/2 <= m < n
# w(0) = 1 when n == 1 (no tw entries exist)
#
# Registers (System V AMD64):
#   rdi = n
#   rsi = tw
#   rdx = x
#   rcx = y

    .text
    .globl fft
    .type fft, @function
fft:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8          # r8 = n
    movq    %rsi, %r9          # r9 = tw
    movq    %rdx, %r10         # r10 = x
    movq    %rcx, %r11         # r11 = y

    xorq    %r12, %r12         # r12 = k, outer loop counter

k_loop:
    cmpq    %r8, %r12
    jge     done

    xorpd   %xmm0, %xmm0       # acc_re
    xorpd   %xmm1, %xmm1       # acc_im

    xorq    %r13, %r13         # r13 = j, inner loop counter

j_loop:
    cmpq    %r8, %r13
    jge     j_done

    # compute idx = (j*k) mod n
    movq    %r13, %rax
    imulq   %r12, %rax         # rax = j*k
    xorq    %rdx, %rdx
    movq    %r8, %rbx
    divq    %rbx                # rax = quotient, rdx = remainder = idx
    movq    %rdx, %r14          # r14 = idx = (j*k) mod n

    cmpq    $1, %r8
    je      w_is_one

    movq    %r8, %r15
    shrq    $1, %r15           # r15 = n/2
    cmpq    %r15, %r14
    jl      w_lower_half

    # upper half: w is the negation of tw[idx - n/2]
    subq    %r15, %r14         # r14 = idx - n/2
    leaq    (%r9,%r14,8), %rax
    leaq    (%rax,%r14,8), %rax  # rax = tw + (idx-n/2)*16
    movsd   (%rax), %xmm4
    movsd   8(%rax), %xmm5
    xorpd   %xmm6, %xmm6
    subsd   %xmm4, %xmm6
    movapd  %xmm6, %xmm4
    xorpd   %xmm6, %xmm6
    subsd   %xmm5, %xmm6
    movapd  %xmm6, %xmm5
    jmp     have_w

w_lower_half:
    leaq    (%r9,%r14,8), %rax
    leaq    (%rax,%r14,8), %rax  # rax = tw + idx*16
    movsd   (%rax), %xmm4
    movsd   8(%rax), %xmm5
    jmp     have_w

w_is_one:
    movsd   one_const(%rip), %xmm4
    xorpd   %xmm5, %xmm5
    jmp     have_w

have_w:
    leaq    (%r10,%r13,8), %rax
    leaq    (%rax,%r13,8), %rax   # rax = x + j*16
    movsd   (%rax), %xmm2
    movsd   8(%rax), %xmm3

    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6         # xmm6 = re*re_w
    movapd  %xmm3, %xmm7
    mulsd   %xmm5, %xmm7         # xmm7 = im*im_w
    subsd   %xmm7, %xmm6         # xmm6 = result_re

    movapd  %xmm2, %xmm7
    mulsd   %xmm5, %xmm7         # xmm7 = re*im_w
    movapd  %xmm3, %xmm2
    mulsd   %xmm4, %xmm2         # xmm2 = im*re_w
    addsd   %xmm2, %xmm7         # xmm7 = result_im

    addsd   %xmm6, %xmm0
    addsd   %xmm7, %xmm1

    incq    %r13
    jmp     j_loop

j_done:
    leaq    (%r11,%r12,8), %rax
    leaq    (%rax,%r12,8), %rax   # rax = y + k*16
    movsd   %xmm0, (%rax)
    movsd   %xmm1, 8(%rax)

    incq    %r12
    jmp     k_loop

done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size fft, .-fft

    .section .rodata
    .align 8
one_const:
    .quad 0x3ff0000000000000   # 1.0 in double
