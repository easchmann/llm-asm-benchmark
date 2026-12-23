.section .text
.globl fft
.type fft, @function
fft:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    # rdi = n, rsi = tw, rdx = x, rcx = y
    movq    %rdi, %rbx        # rbx = n
    movq    %rsi, %r13        # r13 = tw
    movq    %rdx, %r14        # r14 = x
    movq    %rcx, %r15        # r15 = y

    # Handle n == 1
    cmpq    $1, %rbx
    jne     .not_one
    movupd  (%r14), %xmm0     # load x[0], x[1]
    movupd  %xmm0, (%r15)     # store to y[0], y[1]
    jmp     .return

.not_one:
    # Compute log2(n) in r12 (will become twiddle_shift later)
    movq    %rbx, %r12
    bsrq    %r12, %r12        # r12 = log2(n)
    movq    %r12, %r8         # r8 = logn (for bit-reversal)

    # Bit-reversal permutation: copy x -> y in bit-reversed order
    xorq    %rdi, %rdi        # i = 0
.bitrev_loop:
    movq    %rdi, %rsi        # rsi = i (temp)
    movq    %r8, %rcx         # rcx = logn
    xorq    %rdx, %rdx        # rdx = rev = 0
.bitrev_inner:
    shlq    $1, %rdx
    shrq    $1, %rsi
    adcq    $0, %rdx
    decq    %rcx
    jnz     .bitrev_inner
    # rdi = i, rdx = bit-reversed index
    # Compute byte offsets: i*16 and rev*16
    movq    %rdi, %rax
    shlq    $4, %rax          # rax = i*16
    movq    %rdx, %rcx
    shlq    $4, %rcx          # rcx = rev*16
    movupd  (%r14, %rax), %xmm0   # load x[i]
    movupd  %xmm0, (%r15, %rcx)   # store to y[rev]
    incq    %rdi
    cmpq    %rbx, %rdi
    jne     .bitrev_loop

    # FFT stages
    movq    $2, %r9           # r9 = m (stage size)
    leaq    -1(%r8), %r12     # r12 = twiddle_shift = logn - 1

.stage_loop:
    cmpq    %rbx, %r9
    jg      .end_stages

    # m2 = m/2
    movq    %r9, %r10
    shrq    $1, %r10          # r10 = m2

    # w_increment = twiddle_step * 16 = (1 << twiddle_shift) * 16
    movl    %r12d, %ecx       # cl = twiddle_shift
    movq    $16, %r11
    shlq    %cl, %r11         # r11 = w_increment

    # group_end = y + n*16
    movq    %rbx, %rax
    shlq    $4, %rax          # rax = n*16
    addq    %r15, %rax        # rax = y + n*16
    movq    %rax, %r14        # r14 = group_end

    # group_step = m*16
    movq    %r9, %rax
    shlq    $4, %rax          # rax = group_step

    # group_ptr = y
    movq    %r15, %rdi        # rdi = group_ptr

.group_loop:
    cmpq    %r14, %rdi
    jge     .next_stage

    # u_ptr = group_ptr
    movq    %rdi, %rsi        # rsi = u_ptr
    # v_ptr = group_ptr + m2*16
    movq    %rdi, %rdx
    movq    %r10, %rcx
    shlq    $4, %rcx
    addq    %rcx, %rdx        # rdx = v_ptr
    # w_ptr = tw
    movq    %r13, %rcx        # rcx = w_ptr

    # k loop
    xorq    %r8, %r8          # r8 = k = 0
.k_loop:
    # Load u, v, w
    movupd  (%rsi), %xmm4     # u
    movupd  (%rdx), %xmm0     # v
    movupd  (%rcx), %xmm1     # w

    # Complex multiply: t = w * v
    movapd  %xmm0, %xmm2
    mulpd   %xmm1, %xmm2      # xmm2 = (re_v*re_w, im_v*im_w)
    shufpd  $1, %xmm0, %xmm0  # xmm0 = (im_v, re_v)
    mulpd   %xmm1, %xmm0      # xmm0 = (im_v*re_w, re_v*im_w)
    movapd  %xmm2, %xmm3
    shufpd  $1, %xmm3, %xmm3  # xmm3 = (im_v*im_w, re_v*re_w)
    subpd   %xmm3, %xmm2      # xmm2 = (re_v*re_w - im_v*im_w, im_v*im_w - re_v*re_w)
    movapd  %xmm0, %xmm3
    shufpd  $1, %xmm3, %xmm3  # xmm3 = (re_v*im_w, im_v*re_w)
    addpd   %xmm3, %xmm0      # xmm0 = (im_v*re_w + re_v*im_w, re_v*im_w + im_v*re_w)
    unpcklpd %xmm0, %xmm2     # xmm2 = (re_v*re_w - im_v*im_w, im_v*re_w + re_v*im_w) = t

    # u + t, u - t
    movapd  %xmm4, %xmm3
    addpd   %xmm2, %xmm3      # u + t
    movapd  %xmm4, %xmm5
    subpd   %xmm2, %xmm5      # u - t

    # Store results
    movupd  %xmm3, (%rsi)
    movupd  %xmm5, (%rdx)

    # Increment pointers
    addq    $16, %rsi
    addq    $16, %rdx
    addq    %r11, %rcx        # w_ptr += w_increment

    incq    %r8
    cmpq    %r10, %r8
    jne     .k_loop

    # Next group
    addq    %rax, %rdi
    jmp     .group_loop

.next_stage:
    # Prepare for next stage
    shlq    $1, %r9           # m *= 2
    decq    %r12              # twiddle_shift -= 1
    jmp     .stage_loop

.end_stages:
.return:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size fft, .-fft
