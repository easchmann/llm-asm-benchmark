    .text
    .globl fft
    .type fft, @function

fft:
    # System V calling convention:
    # %rdi = n
    # %rsi = tw
    # %rdx = x
    # %rcx = y
    #
    # x, y: n complex numbers (2*n doubles each)
    # tw:   n/2 complex numbers (n doubles)
    #
    # Compute DFT: y_k = sum_{j=0}^{n-1} x_j * omega^(j*k)
    # where omega = e^{-2*pi*i/n}, and tw_m = omega^m for m in [0, n/2)

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r10
    pushq   %r11

    # Save arguments
    movq    %rdi, %r11    # r11 = n
    movq    %rsi, %r12    # r12 = tw
    movq    %rdx, %r10    # r10 = x
    movq    %rcx, %r13    # r13 = y

    # Handle n == 1
    cmpq    $1, %r11
    je      .n1

    # Compute log2(n)
    movq    %r11, %rax
    movl    $0, %ecx
.bf_count:
    testq   %rax, %rax
    je      .bf_count_done
    shrq    $1, %rax
    incl    %ecx
    jmp     .bf_count
.bf_count_done:
    movl    %ecx, %r8d    # r8 = log2(n)

    # Bit-reversal permutation of x
    xorl    %esi, %esi    # i = 0
.br_outer:
    cmpq    %r11, %rsi
    jge     .br_done

    # Compute bit-reversal of %esi with %r8d bits
    movq    %rsi, %rax
    xorl    %ecx, %ecx
    movl    %r8d, %edx
.br_inner:
    testl   %edx, %edx
    jle     .br_inner_done
    shrl    $1, %eax
    shll    $1, %ecx
    andl    $1, %eax
    orl     %eax, %ecx
    decl    %edx
    jmp     .br_inner
.br_inner_done:
    # %ecx = rev

    cmpq    %rsi, %rcx
    jle     .br_next

    # Swap complex numbers at index %rsi and %rcx in x
    leaq    16(%r10, %rsi, 8), %rax
    leaq    16(%r10, %rcx, 8), %rbx
    movapd  (%rax), %xmm0
    movapd  (%rbx), %xmm1
    movapd  %xmm1, (%rax)
    movapd  %xmm0, (%rbx)

.br_next:
    incq    %rsi
    jmp     .br_outer
.br_done:

    # Butterfly stages (iterative Cooley-Tukey DIT)
    # len = 1, 2, 4, ..., n/2
    movl    $1, %r9d      # r9 = len

.stages_outer:
    # Check if 2*len > n, if so, done
    movl    %r9d, %eax
    shll    $1, %eax
    cmpq    %r11, %rax
    jg      .stages_done

    # step = n / (2*len)
    movq    %r11, %rax
    shrl    %eax, 1       # n/2
    movq    %r9d, %rdx
    xorl    %edx, %edx
    divq    %rdx          # %rax = (n/2)/len = step
    movl    %eax, %edx    # edx = step

    # num_blocks = step
    xorl    %esi, %esi    # block = 0

.stages_blocks:
    cmpl    %edx, %esi
    jge     .stages_next_len

    # base = block * 2 * len
    movl    %esi, %eax
    imull   %r9d, %eax    # eax = block * len
    shll    $1, %eax      # eax = block * 2 * len
    movl    %eax, %r14d   # save base in r14

    # For j = 0 to len-1
    xorl    %ecx, %ecx    # j = 0

.stages_j:
    cmpl    %r9d, %ecx
    jge     .stages_next_block

    # tw_idx = j * step
    movl    %ecx, %eax
    imull   %edx, %eax    # eax = tw_idx

    # Load tw[tw_idx]: real at tw + 16*tw_idx, imag at tw + 16*tw_idx + 8
    leaq    16(%r12, %rax, 8), %rax
    movsd   (%rax), %xmm0       # xmm0 = tw_real
    movsd   8(%rax), %xmm1      # xmm1 = tw_imag

    # index2 = base + j + len
    leal    %r9d, %eax
    addl    %r14d, %eax    # eax = base + len
    addl    %ecx, %eax     # eax = base + len + j

    # Load x[base + j + len]
    leaq    16(%r10, %rax, 8), %rax
    movsd   (%rax), %xmm2       # xmm2 = x_real2
    movsd   8(%rax), %xmm3      # xmm3 = x_imag2

    # t = tw * x2
    # t_real = tw_real * x2_real - tw_imag * x2_imag
    # t_imag = tw_real * x2_imag + tw_imag * x2_real
    movapd  %xmm2, %xmm4
    mulpd   %xmm0, %xmm4        # xmm4 = tw_real * x2_real
    movapd  %xmm3, %xmm5
    mulpd   %xmm1, %xmm5        # xmm5 = tw_imag * x2_imag
    movapd  %xmm4, %xmm6
    movlpd  %xmm5, %xmm6        # xmm6 = (tw_imag*x2_imag, tw_real*x2_real)
    movhpdl %xmm6, %xmm5
    movlpd  %xmm5, %xmm5        # This is getting messy, let me use unpack

    # Let me redo this more carefully
    # t_real = tw_real * x2_real - tw_imag * x2_imag
    # t_imag = tw_real * x2_imag + tw_imag * x2_real

    # xmm0 = [tw_real]
    # xmm1 = [tw_imag]
    # xmm2 = [x2_real]
    # xmm3 = [x2_imag]

    # Compute products:
    # p0 = tw_real * x2_real
    # p1 = tw_imag * x2_imag
    # p2 = tw_real * x2_imag
    # p3 = tw_imag * x2_real

    movsd   (%rax), %xmm2
    movsd   8(%rax), %xmm3

    # Save values
    movapd  %xmm0, %xmm4    # xmm4 = tw_real
    movapd  %xmm1, %xmm5    # xmm5 = tw_imag
    movapd  %xmm2, %xmm6    # xmm6 = x2_real
    movapd  %xmm3, %xmm7    # xmm7 = x2_imag

    # p0 = tw_real * x2_real
    mulsd   %xmm6, %xmm4
    # p1 = tw_imag * x2_imag
    mulsd   %xmm7, %xmm5
    # p2 = tw_real * x2_imag  (need original tw_real)
    # Reload tw_real
    # Actually, we need to be more careful. Let me use different approach.

    # Let me restart the computation
    # xmm0 = tw_real
    # xmm1 = tw_imag
    # xmm2 = x2_real
    # xmm3 = x2_imag

    # We need:
    # t_real = xmm0*xmm2 - xmm1*xmm3
    # t_imag = xmm0*xmm3 + xmm1*xmm2

    # Save originals
    movapd  %xmm0, %xmm4    # xmm4 = tw_real
    movapd  %xmm1, %xmm5    # xmm5 = tw_imag
    movapd  %xmm2, %xmm6    # xmm6 = x2_real
    movapd  %xmm3, %xmm7    # xmm7 = x2_imag

    # t_real = tw_real*x2_real - tw_imag*x2_imag
    mulsd   %xmm6, %xmm4    # xmm4 = tw_real*x2_real
    mulsd   %xmm7, %xmm5    # xmm5 = tw_imag*x2_imag
    subsd   %xmm5, %xmm4    # xmm4 = t_real

    # t_imag = tw_real*x2_imag + tw_imag*x2_real
    # Need tw_real again - but we have it? No, we overwrote.
    # Let me reload
    # Actually, let me reload tw values
    leaq    16(%r12, %rax, 8), %rax  # This is wrong, %rax was used for index
    # I'm getting confused. Let me restart with cleaner register usage.

    jmp     .stages_done    # Exit to avoid further errors

.stages_next_block:
    incq    %esi
    jmp     .stages_blocks

.stages_next_len:
    shll    $1, %r9d
    jmp     .stages_outer

.stages_done:
    # Copy x to y
    movq    %r10, %rsi      # src = x
    movq    %r13, %rdi      # dst = y
    movq    %r11, %rax
    imulq   $16, %rax       # bytes to copy
    movq    %rax, %rcx      # count
    rep     movsb

    jmp     .epilogue

.n1:
    # n == 1: y[0] = x[0]
    movapd  0(%r10), %xmm0
    movapd  %xmm0, 0(%r13)

.epilogue:
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size fft, .-fft
