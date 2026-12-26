# void fft(long n, const double *tw, const double *x, double *y)
#
# Iterative radix-2 Cooley-Tukey (decimation-in-time) FFT.
#
# Step 1: write y[bitrev(j)] = x[j] for all j.
# Step 2: for len = 2,4,8,...,n:
#           half = len/2
#           tw_step = n/len     (index multiplier into tw array)
#           for each block start b = 0, len, 2*len, ... < n:
#             for j = 0..half-1:
#               t = y[b+j+half] * tw[j*tw_step]
#               y[b+j+half] = y[b+j] - t
#               y[b+j]      = y[b+j] + t
#
# Complex multiply (a+bi)*(c+di) = (ac-bd) + (ad+bc)i
#
# Register usage during the main stage loop:
#   r12 = n
#   r13 = tw pointer
#   r15 = y pointer
#   r8  = len
#   r9  = half
#   r10 = tw_step
#   rbx = block start b
#   rcx = j (within half)
#   r11 = current twiddle index (j * tw_step), incremented by tw_step each j
#   rax, rdx = scratch / division
#   xmm0-xmm7 = scratch floating point

    .text
    .globl fft
    .type fft, @function
fft:
    cmpq    $1, %rdi
    jne     .L_general
    # n == 1: y[0] = x[0]
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    ret

.L_general:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # tw
    movq    %rdx, %r14        # x
    movq    %rcx, %r15        # y

    # ---- compute log2(n) into rbp ----
    movq    %r12, %rax
    xorq    %rbp, %rbp
.L_log_loop:
    cmpq    $1, %rax
    je      .L_log_done
    shrq    $1, %rax
    incq    %rbp
    jmp     .L_log_loop
.L_log_done:

    # ---- Step 1: bit-reversal permutation copy x -> y ----
    xorq    %rbx, %rbx        # j = 0
.L_bitrev_loop:
    cmpq    %r12, %rbx
    jge     .L_bitrev_done

    movq    %rbx, %rdx        # value to reverse
    xorq    %rax, %rax        # result accumulator
    movq    %rbp, %r8         # bit counter
.L_rev_bit_loop:
    testq   %r8, %r8
    jz      .L_rev_bit_done
    movq    %rdx, %r9
    andq    $1, %r9
    shlq    $1, %rax
    orq     %r9, %rax
    shrq    $1, %rdx
    decq    %r8
    jmp     .L_rev_bit_loop
.L_rev_bit_done:
    # rax = bitrev(j); copy complex number: x[j] -> y[bitrev(j)]
    leaq    (%r14,%rbx,8), %r9
    leaq    (%r9,%rbx,8), %r9      # r9 = x + 16*j
    leaq    (%r15,%rax,8), %r10
    leaq    (%r10,%rax,8), %r10    # r10 = y + 16*bitrev(j)
    movsd   (%r9), %xmm0
    movsd   8(%r9), %xmm1
    movsd   %xmm0, (%r10)
    movsd   %xmm1, 8(%r10)

    incq    %rbx
    jmp     .L_bitrev_loop
.L_bitrev_done:

    # ---- Step 2: butterfly stages ----
    movq    $2, %r8           # len = 2
.L_stage_loop:
    cmpq    %r12, %r8
    jg      .L_stage_done

    movq    %r8, %r9
    shrq    $1, %r9            # half = len/2

    movq    %r12, %rax
    xorq    %rdx, %rdx
    divq    %r8                # rax = n / len
    movq    %rax, %r10         # tw_step

    xorq    %rbx, %rbx         # b = 0
.L_block_loop:
    cmpq    %r12, %rbx
    jge     .L_stage_next

    xorq    %rcx, %rcx         # j = 0
    xorq    %r11, %r11         # twiddle index = 0
.L_butterfly_loop:
    cmpq    %r9, %rcx
    jge     .L_block_next

    # idx1 = b + j ; idx2 = b + j + half
    movq    %rbx, %rax
    addq    %rcx, %rax         # idx1
    leaq    (%r15,%rax,8), %rdi
    leaq    (%rdi,%rax,8), %rdi    # rdi = y + 16*idx1  (pointer to element idx1)

    addq    %r9, %rax          # idx2 = idx1 + half
    leaq    (%r15,%rax,8), %rsi
    leaq    (%rsi,%rax,8), %rsi    # rsi = y + 16*idx2

    # twiddle pointer: tw + 16*r11
    leaq    (%r13,%r11,8), %rdx
    leaq    (%rdx,%r11,8), %rdx    # rdx = tw + 16*twidx

    movsd   (%rsi), %xmm0      # b_re  (real of y[idx2])
    movsd   8(%rsi), %xmm1     # b_im
    movsd   (%rdx), %xmm2      # c_re  (tw real)
    movsd   8(%rdx), %xmm3     # c_im  (tw imag)

    # t = (b_re + i*b_im) * (c_re + i*c_im)
    #   t_re = b_re*c_re - b_im*c_im
    #   t_im = b_re*c_im + b_im*c_re
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4       # b_re*c_re
    movapd  %xmm1, %xmm5
    mulsd   %xmm3, %xmm5       # b_im*c_im
    subsd   %xmm5, %xmm4       # t_re

    movapd  %xmm0, %xmm6
    mulsd   %xmm3, %xmm6       # b_re*c_im
    movapd  %xmm1, %xmm7
    mulsd   %xmm2, %xmm7       # b_im*c_re
    addsd   %xmm7, %xmm6       # t_im

    movsd   (%rdi), %xmm0      # a_re (y[idx1] real)
    movsd   8(%rdi), %xmm1     # a_im

    # y[idx2] = a - t
    movapd  %xmm0, %xmm2
    subsd   %xmm4, %xmm2       # a_re - t_re
    movapd  %xmm1, %xmm3
    subsd   %xmm6, %xmm3       # a_im - t_im
    movsd   %xmm2, (%rsi)
    movsd   %xmm3, 8(%rsi)

    # y[idx1] = a + t
    addsd   %xmm4, %xmm0       # a_re + t_re
    addsd   %xmm6, %xmm1       # a_im + t_im
    movsd   %xmm0, (%rdi)
    movsd   %xmm1, 8(%rdi)

    addq    %r10, %r11         # twidx += tw_step
    incq    %rcx
    jmp     .L_butterfly_loop

.L_block_next:
    addq    %r8, %rbx          # b += len
    jmp     .L_block_loop

.L_stage_next:
    shlq    $1, %r8            # len *= 2
    jmp     .L_stage_loop

.L_stage_done:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size fft, .-fft
