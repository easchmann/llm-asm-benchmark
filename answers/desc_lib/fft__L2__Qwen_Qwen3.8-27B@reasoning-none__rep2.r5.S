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

    # rdi = n, rsi = tw, rdx = x, rcx = y
    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = tw
    movq    %rdx, %r13      # r13 = x
    movq    %rcx, %r14      # r14 = y

    # Handle n == 1
    cmpq    $1, %rbx
    je      .Lfft_n1

    # Precompute n-1 (mask for mod n)
    movq    %rbx, %r10
    decq    %r10            # r10 = n-1

    # Precompute n/2
    movq    %rbx, %r11
    shrq    $1, %r11        # r11 = n/2

    # k loop: k from 0 to n-1
    xorq    %r8, %r8
.Lfft_k_loop:
    cmpq    %rbx, %r8
    jge     .Lfft_done

    # Accumulators: acc_re in xmm0 (lower), acc_im in xmm1 (lower)
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1

    # j loop: j from 0 to n-1
    xorq    %r9, %r9
.Lfft_j_loop:
    cmpq    %rbx, %r9
    jge     .Lfft_j_done

    # idx = (j * k) mod n
    movq    %r9, %rax
    mulq    %r8
    andq    %r10, %rax
    movq    %rax, %r15       # r15 = idx

    # Determine twiddle factor
    cmpq    %r11, %r15
    je      .Lfft_tw_half
    jb      .Lfft_tw_small

.Lfft_tw_large:
    subq    %r11, %r15
    leaq    0(%r12, %r15, 8), %rax
    movsd   0(%rax), %xmm2   # tw_re
    movsd   8(%rax), %xmm3   # tw_im
    # -conj(tw) = (-tw_re, tw_im)
    movabs  $0x8000000000000000, %rax
    movq    %rax, %xmm4
    xorpd   %xmm4, %xmm2
    jmp     .Lfft_tw_loaded

.Lfft_tw_small:
    leaq    0(%r12, %r15, 8), %rax
    movsd   0(%rax), %xmm2   # tw_re
    movsd   8(%rax), %xmm3   # tw_im
    jmp     .Lfft_tw_loaded

.Lfft_tw_half:
    movabs  $0xBFF0000000000000, %rax
    movq    %rax, %xmm2       # tw_re = -1
    xorpd   %xmm3, %xmm3      # tw_im = 0
    jmp     .Lfft_tw_loaded

.Lfft_tw_loaded:
    # xmm2 = tw_re, xmm3 = tw_im
    # Load x[j]
    leaq    0(%r13, %r9, 8), %rax
    movsd   0(%rax), %xmm4    # x_re
    movsd   8(%rax), %xmm5    # x_im

    # Complex multiply
    # real = x_re*tw_re - x_im*tw_im
    movsd   %xmm4, %xmm6
    mulsd   %xmm2, %xmm6      # x_re*tw_re
    movsd   %xmm5, %xmm7
    mulsd   %xmm3, %xmm7      # x_im*tw_im
    subsd   %xmm7, %xmm6      # real part

    # imag = x_re*tw_im + x_im*tw_re
    movsd   %xmm4, %xmm7
    mulsd   %xmm3, %xmm7      # x_re*tw_im
    movsd   %xmm5, %xmm8
    mulsd   %xmm2, %xmm8      # x_im*tw_re
    addsd   %xmm8, %xmm7      # imag part

    # Add to accumulators
    addsd   %xmm6, %xmm0      # acc_re += real
    addsd   %xmm7, %xmm1      # acc_im += imag

    incq    %r9
    jmp     .Lfft_j_loop

.Lfft_j_done:
    # Store y[k]
    leaq    0(%r14, %r8, 16), %rax
    movsd   %xmm0, 0(%rax)    # y[k].re
    movsd   %xmm1, 8(%rax)    # y[k].im

    incq    %r8
    jmp     .Lfft_k_loop

.Lfft_n1:
    movsd   0(%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   %xmm0, 0(%r14)
    movsd   %xmm1, 8(%r14)
    jmp     .Lfft_done

.Lfft_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size fft, .-fft
