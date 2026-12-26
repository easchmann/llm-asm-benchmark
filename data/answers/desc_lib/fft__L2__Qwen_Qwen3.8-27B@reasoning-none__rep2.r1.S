    .text
    .globl fft
    .type fft, @function
fft:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # tw
    movq    %rdx, %r13      # x
    movq    %rcx, %r14      # y

    cmpq    $1, %rbx
    je      .Lexit

    # n >= 2: O(n^2) DFT
    # Precompute half_n = n / 2
    movq    %rbx, %r8
    shrq    $1, %r8         # r8 = n/2

    # Precompute sign flip mask in xmm1 for later use
    movabs  $0x8000000000000000, %rax
    movq    %rax, %xmm1     # xmm1 = sign flip mask (two -0.0 or just sign bits set)

    # Precompute -1.0 constant
    movabs  $0xBFF0000000000000, %rax
    movq    %rax, %xmm6     # xmm6 = -1.0 (lower), but we only need one double
    # Actually, let's just keep it in a register or reload when needed
    # Let me use a local constant approach: I'll just construct it when needed

    movq    $0, %r15        # k = 0
.Lk_loop:
    cmpq    %rbx, %r15
    jge     .Lexit

    xorpd   %xmm0, %xmm0    # acc = (0,0)
    movq    $0, %r11        # j = 0
.Lj_loop:
    cmpq    %rbx, %r11
    jge     .Lj_done

    # r = (j*k) % n
    movq    %r11, %rax
    mulq    %r15
    movq    %rbx, %r9
    divq    %r9
    movq    %rdx, %r10      # r = remainder

    # Determine twiddle factor w_r = omega^r where r in [0, n-1]
    # tw holds omega^m for m in [0, n/2 - 1]
    # If r < n/2: w = tw[r]
    # If r == n/2: w = (-1, 0)
    # If r > n/2: w = -conj(tw[r - n/2])

    cmpq    %r8, %r10
    je      .Lw_half
    jb      .Lw_small
    jmp     .Lw_large

.Lw_small:
    # w = tw[r], r in [0, n/2-1]
    # Address = r12 + r10 * 16
    leaq    0(%r12, %r10, 8), %r9
    movsd   0(%r9), %xmm2    # w_re
    movsd   8(%r9), %xmm3    # w_im
    jmp     .Ldo_mult

.Lw_half:
    # w = (-1.0, 0.0)
    # Load -1.0
    movabs  $0xBFF0000000000000, %rax
    movq    %rax, %xmm2
    xorpd   %xmm3, %xmm3
    jmp     .Ldo_mult

.Lw_large:
    # r > n/2, so r - n/2 is in [1, n/2 - 1]
    subq    %r8, %r10
    # w = -conj(tw[r - n/2])
    # tw[r - n/2] = (a, b), so conj = (a, -b), negated = (-a, b)
    leaq    0(%r12, %r10, 8), %r9
    movsd   0(%r9), %xmm2    # a = Re(tw)
    movsd   8(%r9), %xmm3    # b = Im(tw)
    # w_re = -a, w_im = b
    # Negate a: flip sign bit
    xorpd   %xmm2, %xmm6     # Need sign mask... let me use a different approach
    # Actually, I have xmm1 as the sign flip mask
    # But I used xmm6 for -1.0 earlier. Let me reload the sign mask.
    movabs  $0x8000000000000000, %rax
    movq    %rax, %xmm7
    xorpd   %xmm7, %xmm2     # -a
    # w_im = b, so xmm3 stays as b
    jmp     .Ldo_mult

.Ldo_mult:
    # xmm2 = w_re, xmm3 = w_im
    # Load x[j]
    # Address = r13 + r11 * 16
    leaq    0(%r13, %r11, 8), %r9
    movsd   0(%r9), %xmm4    # x_re
    movsd   8(%r9), %xmm5    # x_im

    # Complex mult: (x_re + i*x_im) * (w_re + i*w_im)
    # real = x_re*w_re - x_im*w_im
    # imag = x_re*w_im + x_im*w_re
    movsd   %xmm4, %xmm6
    mulsd   %xmm2, %xmm6     # x_re * w_re
    movsd   %xmm5, %xmm7
    mulsd   %xmm3, %xmm7     # x_im * w_im
    subsd   %xmm7, %xmm6     # real = x_re*w_re - x_im*w_im

    movsd   %xmm4, %xmm7
    mulsd   %xmm3, %xmm7     # x_re * w_im
    movsd   %xmm5, %xmm8
    mulsd   %xmm2, %xmm8     # x_im * w_re
    addsd   %xmm8, %xmm7     # imag = x_re*w_im + x_im*w_re

    # Add to acc (xmm0): acc = (acc_re, acc_im)
    # xmm0 lower = acc_re, xmm0 upper = acc_im
    # Use unpack to add separately
    movlpd  %xmm0, %xmm8     # xmm8 = (acc_re, acc_re)
    addsd   %xmm6, %xmm8     # xmm8 lower = acc_re + real
    movhpd  %xmm0, %xmm9
    addsd   %xmm7, %xmm9     # xmm9 lower = acc_im + imag
    # Pack back: lower of xmm8, lower of xmm9
    # Use movlpd and movhpd to combine
    movlpd  %xmm8, %xmm0     # xmm0 lower = new acc_re
    movhpd  %xmm9, %xmm0     # xmm0 upper = new acc_im

    jmp     .Lj_next

.Lj_done:
    # Store y[k]
    # Address = r14 + r15 * 16
    leaq    0(%r14, %r15, 8), %r9
    # xmm0 lower = y[k].re, xmm0 upper = y[k].im
    movlpd  %xmm0, 0(%r9)
    movhpd  %xmm0, 8(%r9)

    jmp     .Lk_next

.Lj_next:
    incq    %r11
    jmp     .Lj_loop

.Lk_next:
    incq    %r15
    jmp     .Lk_loop

.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size fft, .-fft
