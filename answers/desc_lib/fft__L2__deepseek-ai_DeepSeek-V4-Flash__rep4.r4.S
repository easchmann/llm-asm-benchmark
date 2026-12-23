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
    subq    $8, %rsp              # align stack to 16 bytes

    movq    %rdi, %r14            # n
    movq    %rsi, %r13            # tw
    movq    %rdx, %r12            # x
    movq    %rcx, %rbx            # y

    # If n == 1, just copy x[0] to y[0]
    cmpq    $1, %r14
    jne     .Lnot_one
    movsd   (%r12), %xmm0
    movsd   %xmm0, (%rbx)
    movsd   8(%r12), %xmm0
    movsd   %xmm0, 8(%rbx)
    jmp     .Ldone_one

.Lnot_one:
    # Save stack point for cleanup
    movq    %rsp, %r15

    # Allocate buffers for even_x, odd_x, even_y, odd_y
    # Each buffer: 16 * (n/2) bytes
    movq    %r14, %rax
    shrq    $1, %rax              # n/2
    shlq    $4, %rax              # 16*(n/2) bytes

    # Allocate even_x
    subq    %rax, %rsp
    movq    %rsp, %r9

    # Allocate odd_x
    subq    %rax, %rsp
    movq    %rsp, %r10

    # Allocate even_y
    subq    %rax, %rsp
    movq    %rsp, %r11

    # Allocate odd_y
    subq    %rax, %rsp
    movq    %rsp, %rbx            # odd_y (temporarily in rbx)

    # Fill even_x and odd_x from x
    movq    %r14, %rax
    shrq    $1, %rax               # half = n/2
    xorq    %rcx, %rcx             # j = 0

.Lfill_loop:
    cmpq    %rax, %rcx
    jge     .Lfill_done

    # Compute offset: 16*j
    movq    %rcx, %rdx
    shlq    $4, %rdx

    # even_x[j] = x[2*j]
    movq    %r12, %rsi
    addq    %rdx, %rsi             # &x[2*j]
    movq    %r9, %rdi
    addq    %rdx, %rdi             # &even_x[j]
    movsd   (%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movsd   %xmm0, (%rdi)
    movsd   %xmm1, 8(%rdi)

    # odd_x[j] = x[2*j+1]
    addq    $16, %rsi              # &x[2*j+1]
    movq    %r10, %rdi
    addq    %rdx, %rdi
    movsd   (%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movsd   %xmm0, (%rdi)
    movsd   %xmm1, 8(%rdi)

    incq    %rcx
    jmp     .Lfill_loop
.Lfill_done:

    # Recursive call: fft(n/2, tw, even_x, even_y)
    movq    %r14, %rax
    shrq    $1, %rax
    movq    %rax, %rdi
    movq    %r13, %rsi
    movq    %r9, %rdx
    movq    %r11, %rcx
    call    fft

    # fft(n/2, tw, odd_x, odd_y)
    movq    %r14, %rax
    shrq    $1, %rax
    movq    %rax, %rdi
    movq    %r13, %rsi
    movq    %r10, %rdx
    movq    %rbx, %rcx
    call    fft

    # Now combine: y[k] = even[k] + tw[k]*odd[k]
    #              y[k+n/2] = even[k] - tw[k]*odd[k]
    movq    %r14, %rax
    shrq    $1, %rax               # half = n/2
    xorq    %rcx, %rcx             # k = 0

.Lcombine_loop:
    cmpq    %rax, %rcx
    jge     .Lcombine_done

    # Load even[k]
    movq    %rcx, %rdx
    shlq    $4, %rdx               # 16*k
    movq    %r11, %rsi
    addq    %rdx, %rsi
    movsd   (%rsi), %xmm0
    movsd   8(%rsi), %xmm1

    # Load odd[k]
    movq    %rbx, %rsi
    addq    %rdx, %rsi
    movsd   (%rsi), %xmm2
    movsd   8(%rsi), %xmm3

    # Load tw[k]
    movq    %r13, %rsi
    addq    %rdx, %rsi
    movsd   (%rsi), %xmm4
    movsd   8(%rsi), %xmm5

    # tw * odd  (complex multiply)
    movapd  %xmm4, %xmm6
    movapd  %xmm5, %xmm7
    mulsd   %xmm2, %xmm6          # re_tw * re_odd
    mulsd   %xmm3, %xmm7          # im_tw * im_odd
    subsd   %xmm7, %xmm6          # re_res = re_tw*re_odd - im_tw*im_odd
    movapd  %xmm4, %xmm7
    mulsd   %xmm3, %xmm7          # re_tw * im_odd
    movapd  %xmm5, %xmm8
    mulsd   %xmm2, %xmm8          # im_tw * re_odd
    addsd   %xmm8, %xmm7          # im_res = re_tw*im_odd + im_tw*re_odd

    # y[k] = even + (tw*odd)
    movapd  %xmm0, %xmm2
    addsd   %xmm6, %xmm2          # real part
    movapd  %xmm1, %xmm3
    addsd   %xmm7, %xmm3          # imag part

    # Store to y[k]
    movq    16(%rbp), %rsi        # get original y pointer (stored at rbp-16? No, this is wrong)
    # Let me use the original y pointer from the stack argument
    movq    16(%rbp), %rsi        # original y
    addq    %rdx, %rsi
    movsd   %xmm2, (%rsi)
    movsd   %xmm3, 8(%rsi)

    # y[k+half] = even - (tw*odd)
    movapd  %xmm0, %xmm2
    subsd   %xmm6, %xmm2
    movapd  %xmm1, %xmm3
    subsd   %xmm7, %xmm3

    # Store to y[k+half]
    movq    16(%rbp), %rsi
    addq    %rdx, %rsi
    movq    %rax, %rdi
    shlq    $4, %rdi               # half*16
    addq    %rdi, %rsi
    movsd   %xmm2, (%rsi)
    movsd   %xmm3, 8(%rsi)

    incq    %rcx
    jmp     .Lcombine_loop
.Lcombine_done:

    # Restore stack and return
    movq    %r15, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Ldone_one:
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size fft, .-fft
