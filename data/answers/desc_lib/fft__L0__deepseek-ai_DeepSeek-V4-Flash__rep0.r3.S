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
    
    movq    %rdi, %r15          # n
    movq    %rsi, %r14          # tw
    movq    %rdx, %r13          # x
    movq    %rcx, %r12          # y
    
    # Compute bits = log2(n)
    xorl    %eax, %eax          # bits = 0
    movq    $1, %rbx            # power = 1
.Lbits_loop:
    cmpq    %rbx, %r15
    jle     .Lbits_done
    incq    %rax
    shlq    $1, %rbx
    jmp     .Lbits_loop
.Lbits_done:
    movq    %rax, %r11          # bits
    
    # Bit-reversal permutation
    xorq    %r8, %r8            # i = 0
.Lperm_outer:
    cmpq    %r15, %r8
    jge     .Lperm_done
    
    # compute r = bit_reverse(i, bits)
    xorl    %r9d, %r9d          # r = 0
    xorl    %r10d, %r10d        # b = 0
.Lbit_loop:
    cmpq    %r11, %r10
    jge     .Lbit_done
    
    # Extract bit (i >> b) & 1
    movq    %r8, %rax
    movq    %r10, %rcx
    shrq    %cl, %rax
    andq    $1, %rax
    
    # Place it at position (bits - 1 - b)
    movq    %r11, %rcx
    subq    $1, %rcx
    subq    %r10, %rcx          # bits - 1 - b
    shlq    %cl, %rax
    orq     %rax, %r9
    
    incq    %r10
    jmp     .Lbit_loop
.Lbit_done:
    
    # y[2*r] = x[2*i]; y[2*r+1] = x[2*i+1]
    movq    %r8, %rax
    shlq    $1, %rax            # 2*i
    movq    %r9, %rcx
    shlq    $1, %rcx            # 2*r
    
    movsd   (%r13,%rax,8), %xmm0
    movsd   8(%r13,%rax,8), %xmm1
    movsd   %xmm0, (%r12,%rcx,8)
    movsd   %xmm1, 8(%r12,%rcx,8)
    
    incq    %r8
    jmp     .Lperm_outer
.Lperm_done:
    
    # FFT stages: len = 2,4,8,...,n
    movq    $2, %rbx            # len = 2
.Lstage_loop:
    cmpq    %r15, %rbx
    jg      .Ldone
    
    # half = len/2
    movq    %rbx, %rax
    shrq    $1, %rax
    movq    %rax, %rcx          # half
    
    # step = n/len
    movq    %r15, %rax
    xorq    %rdx, %rdx
    divq    %rbx                # rax = n/len
    movq    %rax, %r8           # step
    
    # s = 0
    xorq    %r9, %r9            # s
.Ls_loop:
    cmpq    %r15, %r9
    jge     .Lnext_len
    
    # j = 0
    xorq    %r10, %r10          # j
.Lj_loop:
    cmpq    %rcx, %r10          # compare j with half
    jge     .Lnext_s
    
    # tw index = 2*j*step
    movq    %r10, %rax
    imulq   %r8, %rax           # j*step
    shlq    $1, %rax            # 2*j*step
    
    movsd   (%r14,%rax,8), %xmm2    # wr
    movsd   8(%r14,%rax,8), %xmm3   # wi
    
    # a = y + 2*(s+j)
    movq    %r9, %rax
    addq    %r10, %rax
    shlq    $1, %rax
    leaq    (%r12,%rax,8), %rdi
    
    # b = y + 2*(s+j+half)
    movq    %r9, %rax
    addq    %r10, %rax
    addq    %rcx, %rax          # + half
    shlq    $1, %rax
    leaq    (%r12,%rax,8), %rsi
    
    # load b[0], b[1]
    movsd   (%rsi), %xmm4       # b0
    movsd   8(%rsi), %xmm5      # b1
    
    # tr = wr*b0 - wi*b1
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6        # wr*b0
    movapd  %xmm3, %xmm7
    mulsd   %xmm5, %xmm7        # wi*b1
    subsd   %xmm7, %xmm6        # tr
    
    # ti = wr*b1 + wi*b0
    movapd  %xmm2, %xmm7
    mulsd   %xmm5, %xmm7        # wr*b1
    movapd  %xmm3, %xmm8
    mulsd   %xmm4, %xmm8        # wi*b0
    addsd   %xmm8, %xmm7        # ti
    
    # load a[0], a[1]
    movsd   (%rdi), %xmm4       # a0
    movsd   8(%rdi), %xmm5      # a1
    
    # b[0] = a0 - tr ; b[1] = a1 - ti
    movapd  %xmm4, %xmm9
    subsd   %xmm6, %xmm9
    movsd   %xmm9, (%rsi)
    movapd  %xmm5, %xmm9
    subsd   %xmm7, %xmm9
    movsd   %xmm9, 8(%rsi)
    
    # a[0] = a0 + tr ; a[1] = a1 + ti
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%rdi)
    addsd   %xmm7, %xmm5
    movsd   %xmm5, 8(%rdi)
    
    incq    %r10                # j++
    jmp     .Lj_loop
    
.Lnext_s:
    addq    %rbx, %r9           # s += len
    jmp     .Ls_loop
    
.Lnext_len:
    shlq    $1, %rbx            # len *= 2
    jmp     .Lstage_loop
    
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size fft, .-fft
