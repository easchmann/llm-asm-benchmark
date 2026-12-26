### fft.S  
# void fft(long n, const double *tw, const double *x, double *y)  
# System V AMD64 calling convention:  
#   rdi = n  
#   rsi = tw  
#   rdx = x  
#   rcx = y  

    .globl fft
    .text

fft:
    # Save non-volatile registers we use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rsi
    pushq   %rdi
    pushq   %rdx
    pushq   %rcx
    
    # stack alignment not an issue here, we just push
  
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
    # We'll need log2(n)
    movq    %r15, %rax
    xorl    %ebx, %ebx          # ebx = log2(n)
.Llogloop:
    shrq    %rax
    incq    %rbx
    testq   %rax, %rax
    jnz     .Llogloop
    decq    %rbx                # now rbx = log2(n)

    # Bit-reversal permutation
    xorq    %r8, %r8            # j = 0
    xorq    %r9, %r9            # i = 0
.Lbitrev_loop:
    cmpq    %r15, %r9
    jge     .Lbitrev_done

    # if j > i, swap x[i] and x[j] into y (we can directly swap in x->y then we'll fix y later)
    cmpq    %r8, %r9
    jle     .Lno_swap
    # swap complex values
    movq    (%r13, %r9, 16), %rax      # x[i].re, im in 16 bytes
    movq    (%r13, %r8, 16), %rbp
    movq    %rbp, (%r12, %r9, 16)
    movq    %rax, (%r12, %r8, 16)
.Lno_swap:
    # If not swapped, just copy
    cmpq    %r8, %r9
    je      .Lcopy
    jmp     .Lnext_bitrev
.Lcopy:
    movq    (%r13, %r9, 16), %rax
    movq    %rax, (%r12, %r9, 16)
.Lnext_bitrev:
    # Compute next bit-reversed j
    movq    %r15, %rax
    shrq    $1, %rax             # size = n>>1
.Lbitrev_inner:
    testq   %rax, %rax
    jz      .Lbitrev_inner_done
    andq    %r8, %rax
    jz      .Lbitrev_flip
    xorq    %rax, %r8
    shrq    $1, %rax
    jmp     .Lbitrev_inner
.Lbitrev_flip:
    orq     %rax, %r8
    jmp     .Lbitrev_inner_done
.Lbitrev_inner_done:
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

    # compute indices: a = i+j, b = i+j+len/2
    movq    %r8, %rax
    addq    %r9, %rax           # a
    movq    %rax, %rbx
    addq    %r10, %rbx
    shrq    $1, %rbx            # careful: we actually need i+j+len/2

    # fix compute b:
    movq    %r8, %rbp
    addq    %r9, %rbp           # a = i+j
    movq    %r10, %rsi
    shrq    $1, %rsi
    movq    %rbp, %rdi
    addq    %rsi, %rdi          # b = i+j+len/2

    # twiddle index: j*step (in complex, each step is index in tw array)
    movq    %r9, %rax
    imulq   %r11, %rax          # j*step
    shlq    $3, %rax            # each complex is 2 doubles -> 16 bytes, but we need offsets in doubles: multiply by 2 for index

    # Actually tw is complex, so tw[j*step] is at tw + 16*(j*step) but we need complex multiply.
    # We'll just do scalar complex multiplication using SSE2.

    # Load a = y[2a], y[2a+1]   (we already permuted into y)
    movq    %rbp, %rax
    shlq    $1, %rax            # index in doubles
    movsd   (%r12, %rax, 8), %xmm0   # real_a
    movsd   8(%r12, %rax, 8), %xmm1   # imag_a

    # Load b = y[2b], y[2b+1]
    movq    %rdi, %rax
    shlq    $1, %rax
    movsd   (%r12, %rax, 8), %xmm2   # real_b
    movsd   8(%r12, %rax, 8), %xmm3   # imag_b

    # Load twiddle = tw[j*step] : tw + 16*(j*step/2)?? Wait: tw[m] = cos - i sin for m.
    # tw array length n/2 each entry complex. index m = j*step (mod n? not needed since step < n/len and tw has n/2)
    movq    %r9, %rax
    imulq   %r11, %rax
    shlq    $4, %rax            # each complex 16 bytes
    movsd   (%r14, %rax), %xmm4      # tw_re
    movsd   8(%r14, %rax), %xmm5      # tw_im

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
    # now xmm6=res_re, xmm7=res_im

    # compute new a = a + (b*tw)
    movapd  %xmm0, %xmm8
    addsd   %xmm6, %xmm8        # new_a_re
    movapd  %xmm1, %xmm9
    addsd   %xmm7, %xmm9        # new_a_im

    # compute new b = a - (b*tw)
    movapd  %xmm0, %xmm10
    subsd   %xmm6, %xmm10       # new_b_re
    movapd  %xmm1, %xmm11
    subsd   %xmm7, %xmm11       # new_b_im

    # store back to y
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

    # next block
    movq    %r10, %rax
    addq    %rax, %r8           # i += len
    jmp     .Lblock_loop
.Lblock_done:

    # len *= 2
    shlq    $1, %r10
    jmp     .Llen_loop

.Ldone:
    # restore stack
    popq    %rcx
    popq    %rdx
    popq    %rdi
    popq    %rsi
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
