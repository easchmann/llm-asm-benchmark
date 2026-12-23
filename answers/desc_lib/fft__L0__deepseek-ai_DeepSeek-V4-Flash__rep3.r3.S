    .text
    .globl fft
    .type fft, @function

fft:
    # Save registers we will use
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp  # align stack

    movq %rdi, %r12       # n
    movq %rsi, %r13       # tw
    movq %rdx, %r14       # x
    movq %rcx, %r15       # y

    # Compute bits = 0; while ((1L << bits) < n) bits++
    xorl %ebx, %ebx       # bits = 0
    movq $1, %rax
.Lbits_loop:
    cmpq %r12, %rax
    jge .Lbits_done
    incq %rbx
    shlq $1, %rax
    jmp .Lbits_loop
.Lbits_done:

    # Bit-reversal permutation
    xorl %eax, %eax       # i = 0
.Lperm_i:
    cmpq %r12, %rax
    jge .Lperm_done
    
    # Compute r = bit reverse of i (bits bits)
    xorl %r8d, %r8d       # r = 0 (use r8 for the result)
    xorl %edx, %edx       # b = 0
.Lperm_b:
    cmpq %rbx, %rdx
    jge .Lperm_b_done
    
    # Get (i >> b) & 1
    movq %rax, %r9        # temp for i
    movq %rdx, %rcx       # shift count = b
    shrq %cl, %r9
    andq $1, %r9
    
    # shift to position bits - 1 - b
    movq %rbx, %r10       # temp for bits
    subq %rdx, %r10       # bits - b
    decq %r10             # bits - 1 - b
    movq %r10, %rcx
    shlq %cl, %r9
    orq %r9, %r8          # r |= (bit shifted)
    
    incq %rdx
    jmp .Lperm_b
.Lperm_b_done:
    # y[2*r] = x[2*i]; y[2*r+1] = x[2*i+1]
    movq %r8, %r10
    shlq $1, %r10         # 2*r
    movq %rax, %r11
    shlq $1, %r11         # 2*i
    movsd (%r14,%r11,8), %xmm0
    movsd %xmm0, (%r15,%r10,8)
    movsd 8(%r14,%r11,8), %xmm0
    movsd %xmm0, 8(%r15,%r10,8)
    
    incq %rax
    jmp .Lperm_i
.Lperm_done:

    # FFT loop: for (len = 2; len <= n; len *= 2)
    movq $2, %rcx         # len
.Llen_loop:
    cmpq %r12, %rcx
    jg .Llen_done
    
    movq %rcx, %r8        # half = len/2
    shrq $1, %r8
    
    movq %r12, %rax
    xorq %rdx, %rdx
    divq %rcx             # step = n/len (rax = quotient)
    movq %rax, %rsi       # step

    # for (s = 0; s < n; s += len)
    xorq %rdi, %rdi       # s
.Ls_loop:
    cmpq %r12, %rdi
    jge .Ls_done
    
    # for (j = 0; j < half; j++)
    xorl %r10d, %r10d     # j
.Lj_loop:
    cmpq %r8, %r10
    jge .Lj_done
    
    # Compute tw index: 2*j*step and 2*j*step+1
    movq %r10, %r11
    imulq %rsi, %r11
    shlq $1, %r11         # 2*j*step
    movsd (%r13,%r11,8), %xmm0    # wr
    movsd 8(%r13,%r11,8), %xmm1   # wi

    # a = y + 2*(s+j)
    movq %rdi, %rax
    addq %r10, %rax
    shlq $1, %rax         # 2*(s+j)
    # b = y + 2*(s+j+half)
    movq %rdi, %rbx
    addq %r10, %rbx
    addq %r8, %rbx
    shlq $1, %rbx

    # Load b[0], b[1]
    movsd (%r15,%rbx,8), %xmm2    # b[0]
    movsd 8(%r15,%rbx,8), %xmm3   # b[1]

    # tr = wr*b[0] - wi*b[1]
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4    # tr
    
    # ti = wr*b[1] + wi*b[0]
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5    # ti

    # Load a[0], a[1] first
    movsd (%r15,%rax,8), %xmm6    # a[0]
    movsd 8(%r15,%rax,8), %xmm7   # a[1]

    # b[0] = a[0] - tr
    movsd %xmm6, %xmm0
    subsd %xmm4, %xmm0
    movsd %xmm0, (%r15,%rbx,8)
    
    # b[1] = a[1] - ti
    movsd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    movsd %xmm0, 8(%r15,%rbx,8)

    # a[0] = a[0] + tr
    addsd %xmm4, %xmm6
    movsd %xmm6, (%r15,%rax,8)
    
    # a[1] = a[1] + ti
    addsd %xmm5, %xmm7
    movsd %xmm7, 8(%r15,%rax,8)

    incq %r10
    jmp .Lj_loop
.Lj_done:
    addq %rcx, %rdi
    jmp .Ls_loop
.Ls_done:
    shlq $1, %rcx
    jmp .Llen_loop
.Llen_done:

    # Restore registers and return
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size fft, .-fft
