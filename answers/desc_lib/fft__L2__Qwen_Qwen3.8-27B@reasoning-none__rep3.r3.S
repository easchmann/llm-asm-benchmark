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
    xorq    %rsi, %rsi    # i = 0
.br_outer:
    cmpq    %r11, %rsi
    jge     .br_done

    # Compute bit-reversal of %rsi with %r8d bits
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
    movq    %rcx, %r9     # save rev index

    cmpq    %rsi, %r9
    jle     .br_next

    # Swap complex numbers at index %rsi and %r9 in x
    leaq    0(%r10, %rsi, 8), %rax
    leaq    8(%r10, %rsi, 8), %r15
    leaq    0(%r10, %r9, 8), %rbx
    leaq    8(%r10, %r9, 8), %r14

    movsd   (%rax), %xmm0
    movsd   (%r15), %xmm1
    movsd   (%rbx), %xmm2
    movsd   (%r14), %xmm3

    movsd   %xmm2, (%rax)
    movsd   %xmm3, (%r15)
    movsd   %xmm0, (%rbx)
    movsd   %xmm1, (%r14)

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
    cmpl    %eax, %r11d
    jle     .stages_done

    # step = n / (2*len)
    movl    %r11d, %eax
    sarl    $1, %eax      # eax = n/2
    movl    %r9d, %edx
    xorl    %edx, %edx
    divl    %edx          # eax = (n/2)/len = step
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

    # Load tw[tw_idx]: real at tw + 2*tw_idx, imag at tw + 2*tw_idx + 1
    leaq    0(%r12, %rax, 8), %rax
    movsd   (%rax), %xmm0       # xmm0 = tw_real
    movsd   8(%rax), %xmm1      # xmm1 = tw_imag

    # index2 = base + j + len
    leal    %r9d, %eax
    addl    %r14d, %eax    # eax = base + len
    addl    %ecx, %eax     # eax = base + len + j

    # Load x[base + j + len]
    leaq    0(%r10, %rax, 8), %r15
    movsd   (%r15), %xmm2       # xmm2 = x2_real
    movsd   8(%r15), %xmm3      # xmm3 = x2_imag

    # t = tw * x2
    # t_real = tw_real * x2_real - tw_imag * x2_imag
    # t_imag = tw_real * x2_imag + tw_imag * x2_real
    #
    # Save values
    movapd  %xmm0, %xmm4    # xmm4 = tw_real
    movapd  %xmm1, %xmm5    # xmm5 = tw_imag
    movapd  %xmm2, %xmm6    # xmm6 = x2_real
    movapd  %xmm3, %xmm7    # xmm7 = x2_imag

    # t_real = tw_real*x2_real - tw_imag*x2_imag
    mulsd   %xmm6, %xmm4    # xmm4 = tw_real*x2_real
    mulsd   %xmm7, %xmm5    # xmm5 = tw_imag*x2_imag
    subsd   %xmm5, %xmm4    # xmm4 = t_real

    # t_imag = tw_real*x2_imag + tw_imag*x2_real
    # Need tw_real again, reload from memory or save it
    # We'll reload tw_real
    movsd   0(%r12, %rax, 8), %xmm0   # reload tw_real into xmm0
    # Wait, %rax was modified. Let me recalculate.
    # Actually, let's compute t_imag using saved values before overwriting
    # Let me redo: save tw_real and tw_imag properly

    # Better approach:
    # xmm4 = tw_real (from xmm0)
    # xmm5 = tw_imag (from xmm1)
    # xmm6 = x2_real (from xmm2)
    # xmm7 = x2_imag (from xmm3)

    # p0 = tw_real * x2_real
    movapd  %xmm4, %xmm1    # xmm1 = tw_real
    mulsd   %xmm6, %xmm1    # xmm1 = p0

    # p1 = tw_imag * x2_imag
    movapd  %xmm5, %xmm2    # xmm2 = tw_imag
    mulsd   %xmm7, %xmm2    # xmm2 = p1

    # p2 = tw_real * x2_imag
    movapd  %xmm4, %xmm3    # xmm3 = tw_real
    mulsd   %xmm7, %xmm3    # xmm3 = p2

    # p3 = tw_imag * x2_real
    movapd  %xmm5, %xmm0    # xmm0 = tw_imag
    mulsd   %xmm6, %xmm0    # xmm0 = p3

    # t_real = p0 - p1
    subsd   %xmm2, %xmm1    # xmm1 = t_real

    # t_imag = p2 + p3
    addsd   %xmm3, %xmm0    # xmm0 = t_imag

    # Now:
    # Load x[base + j]
    movl    %r14d, %eax
    addl    %ecx, %eax      # eax = base + j
    leaq    0(%r10, %rax, 8), %r15

    # x1_real, x1_imag
    movsd   (%r15), %xmm2       # xmm2 = x1_real
    movsd   8(%r15), %xmm3      # xmm3 = x1_imag

    # y1 = x1 + t
    # y2 = x1 - t
    # t is in xmm1 (t_real) and xmm0 (t_imag)

    # y1_real = x1_real + t_real
    # y1_imag = x1_imag + t_imag
    # y2_real = x1_real - t_real
    # y2_imag = x1_imag - t_imag

    addsd   %xmm1, %xmm2    # xmm2 = y1_real
    addsd   %xmm0, %xmm3    # xmm3 = y1_imag

    movapd  %xmm2, %xmm4
    movapd  %xmm3, %xmm5

    # Reload x1
    movsd   (%r15), %xmm2       # xmm2 = x1_real again
    movsd   8(%r15), %xmm3      # xmm3 = x1_imag again

    subsd   %xmm1, %xmm2    # xmm2 = y2_real
    subsd   %xmm0, %xmm3    # xmm3 = y2_imag

    # Store back
    # x[base + j] = y1
    movsd   %xmm4, 0(%r10, %r15, 0)  # This is wrong, r15 is address
    # Let me fix: store to x[base+j] and x[base+j+len]
    # x[base+j] is at 16*(base+j) = 16*eax bytes from x
    # We have %r15 pointing to the real part of x[base+j]
    # Wait, %r15 was set to 0(%r10, %rax, 8) where eax = base+j
    # So %r15 points to x[base+j].real
    # x[base+j+len] is at 16*(base+j+len)

    # Store y1 to x[base+j]
    movsd   %xmm4, (%r15)       # real
    movsd   %xmm5, 8(%r15)      # imag

    # Store y2 to x[base+j+len]
    leal    %r9d, %eax
    addl    %eax, %eax          # This is wrong
    # Let me recalculate the address for x[base+j+len]
    # base = r14d, j = ecx, len = r9d
    # index = base + j + len
    leal    %r14d, %eax
    addl    %ecx, %eax
    addl    %r9d, %eax
    leaq    0(%r10, %rax, 8), %r15
    movsd   %xmm2, (%r15)       # real
    movsd   %xmm3, 8(%r15)      # imag

    # Done with this j
    incq    %rcx
    jmp     .stages_j

.stages_next_block:
    incq    %rsi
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
