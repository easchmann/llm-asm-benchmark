# x86-64 assembly implementation of FFT
# System V calling convention:
#   %rdi = n
#   %rsi = tw
#   %rdx = x
#   %rcx = y
# Returns: void

    .text
    .globl fft
    .type fft, @function

fft:
    # Save callee-saved registers
    pushq %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbx

    # Prologue
    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = tw
    movq %rdx, %r14      # r14 = x
    movq %rcx, %r15      # r15 = y

    # Compute bits = log2(n)
    # Handle n = 1 case
    cmpq $1, %r12
    je .n_is_one

    # For n > 1, n is a power of 2
    # bits = log2(n)
    # n-1 has the highest set bit at position bits-1
    movq %r12, %rax
    decq %rax            # rax = n - 1
    bsrq %rax, %rcx      # rcx = position of highest set bit of (n-1) = bits - 1
    incq %rcx            # rcx = bits
    movq %rcx, %r11      # r11 = bits

    jmp .bitrev_start

.n_is_one:
    # For n = 1, bits = 0
    xorq %r11, %r11      # r11 = 0
    # Just copy x to y (1 complex number)
    movsd 0(%r14), %xmm0
    movsd 8(%r14), %xmm1
    movsd %xmm0, 0(%r15)
    movsd %xmm1, 8(%r15)
    jmp .butterfly_done

.bitrev_start:
    # Bit-reversal permutation
    # for i = 0 to n-1:
    #   compute r = bit-reverse of i in 'bits' bits
    #   y[2*r] = x[2*i]
    #   y[2*r+1] = x[2*i+1]

    movq $0, %rbx        # rbx = i = 0
.bitrev_outer:
    cmpq %r12, %rbx
    jge .bitrev_done

    # Compute bit-reversal of rbx in r11 bits
    # r = 0
    # for b = 0 to r11-1:
    #   r = (r << 1) | ((rbx >> b) & 1)

    xorq %rsi, %rsi      # rsi = r = 0
    movq $0, %r10        # r10 = b = 0
.br_inner:
    cmpq %r11, %r10
    jge .br_inner_done
    salq $1, %rsi        # r <<= 1
    # Extract bit r10 from rbx
    movq %rbx, %rax
    movq %r10, %rcx
    shrq %rcx, %rax
    andq $1, %rax
    orq %rax, %rsi
    incq %r10
    jmp .br_inner
.br_inner_done:
    # rsi = bit-reversed index
    # Compute source: x[2*rbx] at r14 + 16*rbx
    movq %rbx, %rax
    salq $4, %rax        # rax = 16 * rbx
    addq %r14, %rax      # rax = &x[2*rbx]

    # Compute destination: y[2*rsi] at r15 + 16*rsi
    movq %rsi, %rcx
    salq $4, %rcx        # rcx = 16 * rsi
    addq %r15, %rcx      # rcx = &y[2*rsi]

    # Load and store
    movsd 0(%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd %xmm0, 0(%rcx)
    movsd %xmm1, 8(%rcx)

    incq %rbx
    jmp .bitrev_outer
.bitrev_done:

    # Butterfly stages
    # for len = 2, 4, 8, ..., n:
    #   half = len/2
    #   step = n/len
    #   for s = 0, len, 2*len, ..., n-len:
    #     for j = 0, 1, ..., half-1:
    #       wr = tw[2*j*step], wi = tw[2*j*step+1]
    #       a = y + 2*(s+j)
    #       b = y + 2*(s+j+half)
    #       tr = wr*b[0] - wi*b[1]
    #       ti = wr*b[1] + wi*b[0]
    #       b[0] = a[0] - tr
    #       b[1] = a[1] - ti
    #       a[0] = a[0] + tr
    #       a[1] = a[1] + ti

    # If n = 1, we already handled it above and jumped here
    # For n >= 2, start butterfly stages
    movq $2, %r11        # r11 = len = 2
.butterfly_len_loop:
    cmpq %r12, %r11
    jg .butterfly_done   # if len > n, done

    # half = len/2
    movq %r11, %rax
    sarq $1, %rax        # rax = half = len/2

    # step = n/len
    movq %r12, %rcx
    movq %r11, %rdx
    divq %rdx            # rax = n/len (step), edx = n%len
    movq %rax, %r10      # r10 = step

    # s loop: for s = 0; s < n; s += len
    xorq %rbx, %rbx      # rbx = s = 0
.butterfly_s_loop:
    cmpq %r12, %rbx
    jge .butterfly_s_done

    # j loop: for j = 0; j < half; j++
    xorq %r8, %r8        # r8 = j = 0
.butterfly_j_loop:
    cmpq %rax, %r8       # rax = half
    jge .butterfly_j_done

    # Compute tw index: 2*j*step
    # tw[2*j*step] at r13 + 16*j*step (since each complex is 16 bytes)
    movq %r8, %rax       # rax = j
    mulq %r10            # rax = j * step
    salq $4, %rax        # rax = 16 * j * step
    addq %r13, %rax      # rax = &tw[2*j*step]

    # Load wr and wi
    movsd 0(%rax), %xmm0    # xmm0 = wr
    movsd 8(%rax), %xmm1    # xmm1 = wi

    # Compute a and b pointers
    # a = y + 2*(s+j), so byte offset = 16*(s+j)
    # b = y + 2*(s+j+half), so byte offset = 16*(s+j+half)
    movq %rbx, %rcx        # rcx = s
    addq %r8, %rcx         # rcx = s + j
    salq $4, %rcx          # rcx = 16*(s+j)
    addq %r15, %rcx        # rcx = &y[2*(s+j)] = a

    # b offset = 16*(s+j+half)
    movq %rcx, %rdx        # rdx = 16*(s+j)
    addq %rax, %rdx        # Wait, rax was overwritten
    # Let me recompute b offset properly
    # b offset = 16*(s+j+half)
    movq %rbx, %rdx        # rdx = s
    addq %r8, %rdx         # rdx = s + j
    addq %rax, %rdx        # rdx = s + j + half (where rax = half)
    # Wait, I lost half. Let me save it
    # Actually, let me restructure

    # Let me redo this section more carefully
    # Save half in a register
    movq %rax, %r9         # r9 = half

    # Compute a pointer: y + 16*(s+j)
    movq %rbx, %rcx
    addq %r8, %rcx
    salq $4, %rcx
    addq %r15, %rcx        # rcx = &y[2*(s+j)]

    # Compute b pointer: y + 16*(s+j+half)
    movq %rcx, %rdx
    salq $4, %r9           # Wait, r9 is half, need 16*half
    # Actually, let me compute the offset difference
    # b - a = 16*half
    movq %r9, %rax
    salq $4, %rax          # rax = 16*half
    addq %rax, %rdx        # rdx = a + 16*half = b

    # Load a[0], a[1], b[0], b[1]
    movsd 0(%rcx), %xmm2    # xmm2 = a_re
    movsd 8(%rcx), %xmm3    # xmm3 = a_im
    movsd 0(%rdx), %xmm4    # xmm4 = b_re
    movsd 8(%rdx), %xmm5    # xmm5 = b_im

    # tr = wr * b_re - wi * b_im
    # ti = wr * b_im + wi * b_re

    # Compute tr
    movsd %xmm4, %xmm6       # xmm6 = b_re
    mulsd %xmm0, %xmm6       # xmm6 = wr * b_re
    movsd %xmm5, %xmm7       # xmm7 = b_im
    mulsd %xmm1, %xmm7       # xmm7 = wi * b_im
    subsd %xmm7, %xmm6       # xmm6 = tr

    # Compute ti
    movsd %xmm5, %xmm7       # xmm7 = b_im
    mulsd %xmm0, %xmm7       # xmm7 = wr * b_im
    movsd %xmm4, %xmm0       # xmm0 = b_re
    mulsd %xmm1, %xmm0       # xmm0 = wi * b_re
    addsd %xmm0, %xmm7       # xmm7 = ti

    # Now:
    #   xmm6 = tr
    #   xmm7 = ti
    #   xmm2 = a_re
    #   xmm3 = a_im

    # b[0] = a_re - tr
    movsd %xmm2, %xmm4       # xmm4 = a_re
    subsd %xmm6, %xmm4       # xmm4 = a_re - tr = new b[0]

    # b[1] = a_im - ti
    movsd %xmm3, %xmm5       # xmm5 = a_im
    subsd %xmm7, %xmm5       # xmm5 = a_im - ti = new b[1]

    # a[0] = a_re + tr
    addsd %xmm6, %xmm2       # xmm2 = a_re + tr = new a[0]

    # a[1] = a_im + ti
    addsd %xmm7, %xmm3       # xmm3 = a_im + ti = new a[1]

    # Store back
    # b is at rdx
    movsd %xmm4, 0(%rdx)     # new b[0]
    movsd %xmm5, 8(%rdx)     # new b[1]

    # a is at rcx
    movsd %xmm2, 0(%rcx)     # new a[0]
    movsd %xmm3, 8(%rcx)     # new a[1]

    # j++
    incq %r8
    jmp .butterfly_j_loop
.butterfly_j_done:
    # s += len
    addq %r11, %rbx
    jmp .butterfly_s_loop
.butterfly_s_done:
    # len *= 2
    salq $1, %r11
    jmp .butterfly_len_loop
.butterfly_done:
    # Fall through to epilogue

    # Epilogue
    popq %rbx
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

    .size fft, .-fft
