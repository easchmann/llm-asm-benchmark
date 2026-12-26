    .file   "fft.S"
    .globl  fft
    .type   fft, @function

fft:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    
    # Arguments: n=%rdi, tw=%rsi, x=%rdx, y=%rcx
    movq    %rdi, %r12    # r12 = n
    movq    %rsi, %r13    # r13 = tw
    movq    %rdx, %r14    # r14 = x
    movq    %rcx, %r15    # r15 = y
    
    # Check n == 1
    cmpq    $1, %r12
    je      fft_n1

fft_main:
    # n >= 2, power of 2
    # Precompute n_minus_1 = n - 1
    movq    %r12, %r10
    decq    %r10          # r10 = n - 1
    movq    %r12, %r11
    shrq    $1, %r11      # r11 = n/2
    
    # Load -1.0 into xmm6 for sign negation
    # -1.0 in double precision is 0xBFF0000000000000
    movabsq $0xBFF0000000000000, %r8
    movq    %r8, %xmm6        # xmm6 = -1.0

    # Outer loop: k from 0 to n-1
    movq    $0, %rax      # k = 0
    
outer_loop:
    # y[k] = 0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r15,%rax,8)
    movsd   %xmm0, 8(%r15,%rax,8)
    
    # Inner loop: j from 0 to n-1
    movq    $0, %rcx        # j = 0
    
inner_loop:
    # m = (j * k) & (n - 1)
    movq    %rcx, %r8
    mulq    %rax            # r8:rax = j * k
    andq    %r10, %rax      # rax = m
    
    cmpq    %r11, %rax
    jb      w_positive
    
    # m >= n/2: w = -tw[m - n/2]
    subq    %r11, %rax
    leaq    (0)(%r13,%rax,8), %r9   # r9 = &tw[m - n/2].real
    movsd   0(%r9), %xmm2
    movsd   8(%r9), %xmm3
    # Negate both
    mulsd   %xmm6, %xmm2    # xmm2 = -tw[m'].real
    mulsd   %xmm6, %xmm3    # xmm3 = -tw[m'].imag
    jmp     w_loaded
    
w_positive:
    leaq    (0)(%r13,%rax,8), %r9   # r9 = &tw[m].real
    movsd   0(%r9), %xmm2
    movsd   8(%r9), %xmm3

w_loaded:
    # Load x[j]
    leaq    (0)(%r14,%rcx,8), %r8    # r8 = &x[j].real
    movsd   0(%r8), %xmm4   # a = x[j].real
    movsd   8(%r8), %xmm5   # b = x[j].imag
    
    # Complex multiply: (a+bi)(c+di) where c=xmm2, d=xmm3
    # real = a*c - b*d
    # imag = a*d + b*c
    
    movsd   %xmm4, %xmm7
    mulsd   %xmm2, %xmm7    # xmm7 = a*c
    
    movsd   %xmm5, %xmm0
    mulsd   %xmm3, %xmm0    # xmm0 = b*d
    
    subsd   %xmm0, %xmm7    # xmm7 = a*c - b*d (real part)
    
    movsd   %xmm4, %xmm0
    mulsd   %xmm3, %xmm0    # xmm0 = a*d
    
    mulsd   %xmm2, %xmm5    # xmm5 = b*c
    
    addsd   %xmm5, %xmm0    # xmm0 = a*d + b*c (imag part)
    
    # Add to y[k]
    movsd   0(%r15,%rax,8), %xmm1
    addsd   %xmm7, %xmm1
    movsd   %xmm1, 0(%r15,%rax,8)
    
    movsd   8(%r15,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%r15,%rax,8)
    
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jl      inner_loop
    
    addq    $1, %rax
    cmpq    %r12, %rax
    jl      outer_loop

fft_n1:
    # y[0] = x[0]
    movsd   0(%r14), %xmm0
    movsd   8(%r14), %xmm1
    movsd   %xmm0, 0(%r15)
    movsd   %xmm1, 8(%r15)

fft_done:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
