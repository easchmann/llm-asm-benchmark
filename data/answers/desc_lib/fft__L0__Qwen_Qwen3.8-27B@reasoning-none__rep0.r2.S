    .text
    .globl fft
    .type fft, @function

fft:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    subq    $32, %rsp

    # %rdi = n, %rsi = tw, %rdx = x, %rcx = y
    # Save to callee-saved
    movq    %rsi, %r8      # r8 = tw
    movq    %rdx, %r9      # r9 = x
    movq    %rcx, %r10     # r10 = y

    # Compute bits = log2(n)
    movq    %rdi, %r11
    testq   %r11, %r11
    jle     .Lbits_zero
    bsrl    %r11, %r11
    jmp     .Lbits_done
.Lbits_zero:
    movq    $0, %r11
.Lbits_done:
    # r11 = bits

    # Bit-reversal permutation
    movq    $0, %r12         # r12 = i
    cmpq    %rdi, %r12
    jge     .Lbitrev_done

.Lbitrev_loop:
    # r12 = i
    movq    $0, %r13         # r13 = r
    movq    %r11, %r14       # r14 = bits
    testq   %r14, %r14
    je      .Lbitrev_inner_done

    movq    $0, %r15         # r15 = b
.Lbitrev_inner:
    movq    %r12, %rax
    shlq    %r15, %rax
    andq    $1, %rax

    movq    %r11, %rbx
    decq    %rbx
    subq    %r15, %rbx       # rbx = bits - 1 - b

    testq   %rbx, %rbx
    jle     .Lbitrev_inner_next
    shlq    %rbx, %rax

.Lbitrev_inner_next:
    orq     %rax, %r13
    incq    %r15
    cmpq    %r14, %r15
    jl      .Lbitrev_inner

.Lbitrev_inner_done:
    # r13 = r
    movq    %r12, %rax
    leaq    (%rax, %rax, 7), %rax   # rax = i * 8
    shlq    $1, %rax                 # rax = i * 16

    movq    %r13, %rbx
    leaq    (%rbx, %rbx, 7), %rbx   # rbx = r * 8
    shlq    $1, %rbx                 # rbx = r * 16

    # Load from x
    movlpd  (%r9, %rax), %xmm0
    movhpd  (%r9, %rax), %xmm1

    # Store to y
    movlpd  %xmm0, (%r10, %rbx)
    movhpd  %xmm1, (%r10, %rbx)

    incq    %r12
    cmpq    %rdi, %r12
    jl      .Lbitrev_loop

.Lbitrev_done:
    # FFT butterflies
    movq    $2, %r12         # r12 = len
    cmpq    %rdi, %r12
    jg      .Lfft_done

.Lfft_len_loop:
    movq    %r12, %rax
    shrq    $1, %rax
    movq    %rax, %r13       # r13 = half

    xorq    %rdx, %rdx
    movq    %rdi, %rax
    divq    %r12
    movq    %rax, %r14       # r14 = step

    movq    $0, %r15         # r15 = s
    cmpq    %rdi, %r15
    jge     .Lfft_next_len

.Lfft_s_loop:
    movq    $0, %r11         # r11 = j
    cmpq    %r13, %r11
    jge     .Lfft_next_s

.Lfft_j_loop:
    # r11 = j, r15 = s, r13 = half, r14 = step
    # tw offset = 16 * j * step
    movq    %r11, %rax
    imulq   %r14, %rax
    leaq    (%rax, %rax, 7), %rax
    shlq    $1, %rax
    movq    %rax, %rbx       # rbx = tw byte offset

    # a offset = 16 * (s + j)
    leaq    (%r15, %r11), %rax
    leaq    (%rax, %rax, 7), %rax
    shlq    $1, %rax
    movq    %rax, %rcx       # rcx = a byte offset

    # b offset = 16 * (s + j + half)
    leaq    (%r15, %r11, %r13), %rax
    leaq    (%rax, %rax, 7), %rax
    shlq    $1, %rax
    movq    %rax, %rdx       # rdx = b byte offset

    # Load wr, wi from tw
    movlpd  (%r8, %rbx), %xmm0
    movhpd  (%r8, %rbx), %xmm1

    # Load a0, a1
    movlpd  (%r10, %rcx), %xmm2
    movhpd  (%r10, %rcx), %xmm3

    # Load b0, b1
    movlpd  (%r10, %rdx), %xmm4
    movhpd  (%r10, %rdx), %xmm5

    # tr = wr*b0 - wi*b1
    movlpd  %xmm4, %xmm6
    mulsd   %xmm0, %xmm6
    movlpd  %xmm5, %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6

    # ti = wr*b1 + wi*b0
    movlpd  %xmm5, %xmm7
    mulsd   %xmm0, %xmm7
    movlpd  %xmm4, %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm7

    # new_b0 = a0 - tr
    movlpd  %xmm2, %xmm4
    subsd   %xmm6, %xmm4

    # new_b1 = a1 - ti
    movlpd  %xmm3, %xmm5
    subsd   %xmm7, %xmm5

    # new_a0 = a0 + tr
    addsd   %xmm6, %xmm2

    # new_a1 = a1 + ti
    addsd   %xmm7, %xmm3

    # Store new_b
    movlpd  %xmm4, (%r10, %rdx)
    movhpd  %xmm5, (%r10, %rdx)

    # Store new_a
    movlpd  %xmm2, (%r10, %rcx)
    movhpd  %xmm3, (%r10, %rcx)

    incq    %r11
    cmpq    %r13, %r11
    jl      .Lfft_j_loop

.Lfft_next_s:
    addq    %r12, %r15
    cmpq    %rdi, %r15
    jl      .Lfft_s_loop

.Lfft_next_len:
    shlq    $1, %r12
    cmpq    %rdi, %r12
    jle     .Lfft_len_loop

.Lfft_done:
    addq    $32, %rsp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size fft, .-fft
