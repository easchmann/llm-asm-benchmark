    .globl fft
    .text

fft:
    # Save non-volatile registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r14          # r14 = tw
    movq    %rdx, %r13          # r13 = x
    movq    %rcx, %r12          # r12 = y

    # If n == 1, just copy x[0] to y[0] (complex)
    cmpq    $1, %r15
    jne     .Lgeneral
    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   %xmm0, (%r12)
    movsd   %xmm1, 8(%r12)
    jmp     .Ldone

.Lgeneral:
    # We will implement an iterative Cooley-Tukey FFT
    # Step 1: bit-reversal permutation of x into y
    
    # Compute log2(n)
    movq    %r15, %rax
    xorl    %ebx, %ebx          # ebx = log2(n)
.Llogloop:
    shrq    %rax
    incq    %rbx
    testq   %rax, %rax
    jnz     .Llogloop
    decq    %rbx                # now rbx = log2(n)

    # Bit-reversal permutation
    xorq    %r8, %r8            # j = 0 (bit-reversed index)
    xorq    %r9, %r9            # i = 0 (original index)
    
.Lbitrev_loop:
    cmpq    %r15, %r9
    jge     .Lbitrev_done

    # Copy x[i] to y[j] (where j is bit-reversed i)
    # Complex number is 16 bytes, so index*16 = index*2 doubles
    movq    (%r13, %r9, 8), %rax      # x[i].re (first double of complex i)
    movq    8(%r13, %r9, 8), %rbp     # x[i].im (second double of complex i)
    movq    %rax, (%r12, %r8, 8)
    movq    %rbp, 8(%r12, %r8, 8)

    # Compute next bit-reversed j
    # Standard bit-reversal algorithm
    movq    %r15, %rax
    shrq    $1, %rax            # size = n>>1
.Lbitrev_inner:
    testq   %rax, %rax
    jz      .Lbitrev_next
    andq    %rax, %r8
    jnz     .Lbitrev_xor
    orq     %rax, %r8
    jmp     .Lbitrev_next
.Lbitrev_xor:
    xorq    %rax, %r8
    shrq    $1, %rax
    jmp     .Lbitrev_inner
.Lbitrev_next:
    incq    %r9
    jmp     .Lbitrev_loop
    
.Lbitrev_done:
    # Now y contains bit-reversed data.
    # Step 2: iterative FFT
    # len = 2
    movq    $2, %r10            # len = 2
.Llen_loop:
    cmpq    %r15, %r10
    jg      .Ldone              # if len > n, done

    # Compute step = n / len
    movq    %r15, %rax
    xorq    %rdx, %rdx
    divq    %r10                # rax = n/len
    movq    %rax, %r11          # r11 = step

    # For each block
    xorq    %r8, %r8            # i = 0 (block start)
.Lblock_loop:
    cmpq    %r15, %r8
    jge     .Lblock_done

    # For each j in block from 0 to len/2-1
    xorq    %r9, %r9            # j = 0
.Lbutterfly_loop:
    cmpq    %r10, %r9
    jge     .Lbutterfly_done

    # Compute indices: a = i+j, b = i+j+len/2
    movq    %r8, %rbp
    addq    %r9, %rbp           # a = i+j
    movq    %r10, %rax
    shrq    $1, %rax
    addq    %rbp, %rax          # b = i+j+len/2
    movq    %rax, %rdi          # rdi = b

    # Load twiddle = tw[j*step]
    movq    %r9, %rax
    imulq   %r11, %rax          # j*step
    # tw is complex array, each element is 16 bytes = 2 doubles
    # So offset = (j*step)*2 doubles
    shlq    $1, %rax            # multiply by 2 for doubles
    movsd   (%r14, %rax, 8), %xmm4      # tw_re
    movsd   8(%r14, %rax, 8), %xmm5      # tw_im

    # Load a = y[2*a], y[2*a+1] (complex a)
    movq    %rbp, %rax
    shlq    $1, %rax            # index in doubles = 2*a
    movsd   (%r12, %rax, 8), %xmm0   # real_a
    movsd   8(%r12, %rax, 8), %xmm1   # imag_a

    # Load b = y[2*b], y[2*b+1] (complex b)
    movq    %rdi, %rax
    shlq    $1, %rax
    movsd   (%r12, %rax, 8), %xmm2   # real_b
    movsd   8(%r12, %rax, 8), %xmm3   # imag_b

    # Compute (b * tw) complex:
    # result_re = br*tr - bi*ti
    # result_im = br*ti + bi*tr
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6        # br*tr
    movapd  %xmm3, %xmm7
    mulsd   %xmm5, %xmm7        # bi*ti
    subsd   %xmm7, %xmm6        # br*tr - bi*ti -> res_re
    movapd  %xmm2, %xmm7
    mulsd   %xmm5, %xmm7        # br*ti
    movapd  %xmm3, %xmm8
    mulsd   %xmm4, %xmm8        # bi*tr
    addsd   %xmm8, %xmm7        # br*ti + bi*tr -> res_im

    # Compute new a = a + (b*tw)
    movapd  %xmm0, %xmm8
    addsd   %xmm6, %xmm8        # new_a_re
    movapd  %xmm1, %xmm9
    addsd   %xmm7, %xmm9        # new_a_im

    # Compute new b = a - (b*tw)
    movapd  %xmm0, %xmm10
    subsd   %xmm6, %xmm10       # new_b_re
    movapd  %xmm1, %xmm11
    subsd   %xmm7, %xmm11       # new_b_im

    # Store back to y
    movq    %rbp, %rax
    shlq    $1, %rax
    movsd   %xmm8, (%r12, %rax, 8)
    movsd   %xmm9, 8(%r12, %rax, 8)
    movq    %rdi, %rax
    shlq    $1, %rax
    movsd   %xmm10, (%r12, %rax, 8)
    movsd   %xmm11, 8(%r12, %rax, 8)

    incq    %r9
    jmp     .Lbutterfly_loop
.Lbutterfly_done:

    # Next block
    movq    %r10, %rax
    addq    %rax, %r8           # i += len
    jmp     .Lblock_loop
.Lblock_done:

    # len *= 2
    shlq    $1, %r10
    jmp     .Llen_loop

.Ldone:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
