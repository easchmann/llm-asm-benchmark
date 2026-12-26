    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y

fft:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # tw
    movq    %rdx, %r14              # x
    movq    %rcx, %r15              # y

    cmpq    $1, %r12
    jne     .L_fft_not_one
    # n == 1: copy x[0] to y[0]
    movsd   (%r14), %xmm0
    movsd   8(%r14), %xmm1
    movsd   %xmm0, (%r15)
    movsd   %xmm1, 8(%r15)
    jmp     .L_fft_done

.L_fft_not_one:
    # Allocate temp space for bit-reversal permutation
    # We need 2*n doubles for temp
    leaq    (,%r12,8), %rax         # n*8
    shlq    $1, %rax                # 2*n*8 = n*16
    subq    %rax, %rsp
    movq    %rsp, %rbx              # temp buffer

    # Bit-reversal permutation
    xorl    %ecx, %ecx              # i = 0
.L_bitrev_loop:
    cmpq    %r12, %rcx
    jge     .L_bitrev_done
    # Compute j = bit-reverse(i) for log2(n) bits
    movq    %rcx, %rax
    movq    %r12, %rdx
    shrq    $1, %rdx                # n/2
    xorl    %r8d, %r8d              # j = 0
.L_rev_inner:
    testq   %rdx, %rdx
    jle     .L_rev_done
    shlq    $1, %r8
    testq   %rax, %rax
    jz      .L_bit_skip
    incq    %r8
.L_bit_skip:
    shrq    $1, %rax
    shrq    $1, %rdx
    jmp     .L_rev_inner
.L_rev_done:
    # if j > i, swap x[i] and x[j] into temp (then copy back)
    cmpq    %rcx, %r8
    jle     .L_no_swap
    # swap
    movsd   (%r14,%rcx,8), %xmm0     # x[2i] re
    movsd   8(%r14,%rcx,8), %xmm1    # x[2i] im
    movsd   (%r14,%r8,8), %xmm2      # x[2j] re
    movsd   8(%r14,%r8,8), %xmm3     # x[2j] im
    movsd   %xmm2, (%r14,%rcx,8)
    movsd   %xmm3, 8(%r14,%rcx,8)
    movsd   %xmm0, (%r14,%r8,8)
    movsd   %xmm1, 8(%r14,%r8,8)
.L_no_swap:
    incq    %rcx
    jmp     .L_bitrev_loop
.L_bitrev_done:

    # Now copy permuted x into y
    movq    %r14, %rax              # source
    movq    %r15, %rcx              # dest
    movq    %r12, %rdx              # count
    shlq    $1, %rdx                # 2*n doubles
    shlq    $3, %rdx                # bytes
    movq    %rdx, %r9
    xorl    %r8d, %r8d
.L_copy_y:
    cmpq    %r9, %r8
    jge     .L_copy_y_done
    movsd   (%rax,%r8), %xmm0
    movsd   %xmm0, (%rcx,%r8)
    addq    $8, %r8
    jmp     .L_copy_y
.L_copy_y_done:

    # Main FFT loops
    movq    $2, %r10                # len = 2
.L_len_loop:
    cmpq    %r12, %r10
    jg      .L_len_done
    movq    %r10, %r11              # len2 = len
    shrq    $1, %r11                # len/2
    # stride = n / len
    movq    %r12, %rax
    xorl    %edx, %edx
    divq    %r10
    movq    %rax, %r8               # stride

    # for i in steps of len
    xorl    %esi, %esi              # i = 0
.L_i_loop:
    cmpq    %r12, %rsi
    jge     .L_i_done
    # for j from 0 to len/2-1
    xorl    %edi, %edi              # j = 0
.L_j_loop:
    cmpq    %r11, %rdi
    jge     .L_j_done

    # index of twiddle = j*stride
    movq    %rdi, %rax
    imulq   %r8, %rax               # j*stride
    # tw[rax] = (re, im)
    movsd   (%r13,%rax,8), %xmm4    # tw_re
    movsd   8(%r13,%rax,8), %xmm5   # tw_im

    # indices:
    # k1 = i + j
    movq    %rsi, %rbx
    addq    %rdi, %rbx
    # k2 = i + j + len/2
    movq    %rbx, %rcx
    addq    %r11, %rcx

    # load y[k1] and y[k2]
    movsd   (%r15,%rbx,8), %xmm0    # re1
    movsd   8(%r15,%rbx,8), %xmm1   # im1
    movsd   (%r15,%rcx,8), %xmm2    # re2
    movsd   8(%r15,%rcx,8), %xmm3   # im2

    # compute u = y[k2] * tw
    # u_re = re2*tw_re - im2*tw_im
    movsd   %xmm2, %xmm6
    mulsd   %xmm4, %xmm6            # re2*tw_re
    movsd   %xmm3, %xmm7
    mulsd   %xmm5, %xmm7            # im2*tw_im
    subsd   %xmm7, %xmm6            # u_re
    # u_im = re2*tw_im + im2*tw_re
    movsd   %xmm2, %xmm7
    mulsd   %xmm5, %xmm7            # re2*tw_im
    movsd   %xmm3, %xmm2
    mulsd   %xmm4, %xmm2            # im2*tw_re
    addsd   %xmm2, %xmm7            # u_im
    movsd   %xmm7, %xmm3            # u_im

    # t = y[k1] + u
    movsd   %xmm0, %xmm2
    addsd   %xmm6, %xmm2            # sum_re
    movsd   %xmm1, %xmm7
    addsd   %xmm3, %xmm7            # sum_im

    # y[k1] = t
    movsd   %xmm2, (%r15,%rbx,8)
    movsd   %xmm7, 8(%r15,%rbx,8)

    # t = y[k1] - u (before modification, we use old y[k1])
    movsd   %xmm0, %xmm2
    subsd   %xmm6, %xmm2            # diff_re
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7            # diff_im

    # y[k2] = t
    movsd   %xmm2, (%r15,%rcx,8)
    movsd   %xmm7, 8(%r15,%rcx,8)

    incq    %rdi
    jmp     .L_j_loop
.L_j_done:
    # i += len
    addq    %r10, %rsi
    jmp     .L_i_loop
.L_i_done:
    shlq    $1, %r10
    jmp     .L_len_loop
.L_len_done:

    # restore stack
.L_fft_done:
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
