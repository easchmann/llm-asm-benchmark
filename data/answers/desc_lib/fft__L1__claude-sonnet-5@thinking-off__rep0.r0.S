/* call-id: 453070 */
.text
.globl fft
.type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # handle n == 1 specially: y[0] = x[0]
    cmpq    $1, %rdi
    jne     .Lgeneral

    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    jmp     .Ldone

.Lgeneral:
    # n >= 2
    # r12 = n, r13 = tw, r14 = x, r15 = y
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    movq    %r12, %rbx          # rbx = n/2 (half)
    sarq    $1, %rbx

    xorq    %r8, %r8            # r8 = k, loop over k from 0 to n-1
.Lk_loop:
    cmpq    %r12, %r8
    jge     .Ldone

    xorpd   %xmm0, %xmm0        # acc_re
    xorpd   %xmm1, %xmm1        # acc_im

    xorq    %r9, %r9            # r9 = j
    xorq    %r10, %r10          # r10 = running m = j*k mod n (incremented by k each step, mod n)

.Lj_loop:
    cmpq    %r12, %r9
    jge     .Lj_done

    # load x[j]
    movq    %r9, %rax
    shlq    $4, %rax            # j*16
    movsd   (%r14,%rax), %xmm2  # x_re
    movsd   8(%r14,%rax), %xmm3 # x_im

    # determine w(m): m = r10, currently in [0, n)
    movq    %r10, %rax
    cmpq    %rbx, %rax
    jl      .Luse_pos

    # m >= n/2: w = -tw[m - n/2]
    subq    %rbx, %rax
    shlq    $4, %rax
    movsd   (%r13,%rax), %xmm4
    movsd   8(%r13,%rax), %xmm5
    # negate
    xorpd   %xmm6, %xmm6
    subsd   %xmm4, %xmm6
    movapd  %xmm6, %xmm4
    xorpd   %xmm6, %xmm6
    subsd   %xmm5, %xmm6
    movapd  %xmm6, %xmm5
    jmp     .Lw_ready

.Luse_pos:
    # m < n/2: w = tw[m]  (when n==... this covers m in [0, n/2))
    shlq    $4, %rax
    movsd   (%r13,%rax), %xmm4
    movsd   8(%r13,%rax), %xmm5

.Lw_ready:
    # complex multiply: (x_re + i x_im) * (w_re + i w_im)
    # re = x_re*w_re - x_im*w_im
    # im = x_re*w_im + x_im*w_re
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6        # x_re*w_re
    movapd  %xmm3, %xmm7
    mulsd   %xmm5, %xmm7        # x_im*w_im
    subsd   %xmm7, %xmm6        # re part
    addsd   %xmm6, %xmm0        # acc_re += re

    movapd  %xmm2, %xmm6
    mulsd   %xmm5, %xmm6        # x_re*w_im
    movapd  %xmm3, %xmm7
    mulsd   %xmm4, %xmm7        # x_im*w_re
    addsd   %xmm7, %xmm6        # im part
    addsd   %xmm6, %xmm1        # acc_im += im

    # advance m by k, mod n
    addq    %r8, %r10
    cmpq    %r12, %r10
    jl      .Lm_ok
    subq    %r12, %r10
.Lm_ok:

    incq    %r9
    jmp     .Lj_loop

.Lj_done:
    # store y[k]
    movq    %r8, %rax
    shlq    $4, %rax
    movsd   %xmm0, (%r15,%rax)
    movsd   %xmm1, 8(%r15,%rax)

    incq    %r8
    jmp     .Lk_loop

.Ldone:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size fft, .-fft
