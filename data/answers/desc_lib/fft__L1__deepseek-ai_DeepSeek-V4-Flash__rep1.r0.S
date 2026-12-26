    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y

fft:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15        # n
    mov     %rsi, %r14        # tw
    mov     %rdx, %r13        # x
    mov     %rcx, %r12        # y

    # Check if n == 1
    cmp     $1, %r15
    jne     .L_fft_main

    # n == 1: y[0] = x[0] * 1 (just copy)
    movsd   (%r13), %xmm0
    movsd   %xmm0, (%r12)
    movsd   8(%r13), %xmm0
    movsd   %xmm0, 8(%r12)
    jmp     .L_fft_done

.L_fft_main:
    # Loop over k = 0 .. n-1
    xor     %rbx, %rbx        # k counter
.L_k_loop:
    # Initialize accumulator for y[k] = 0
    xorpd   %xmm0, %xmm0      # real part accumulator
    xorpd   %xmm1, %xmm1      # imag part accumulator

    # Loop over j = 0 .. n-1
    xor     %rcx, %rcx        # j counter
.L_j_loop:
    # Compute index = j*k mod n
    mov     %rcx, %rax
    imul    %rbx, %rax
    xor     %rdx, %rdx
    div     %r15              # rax = j*k, rdx = j*k mod n
    mov     %rdx, %rsi        # m = j*k mod n

    # Get w(m): if m < n/2, tw[m]; else -tw[m - n/2]
    mov     %r15, %rax
    shr     $1, %rax          # n/2
    cmp     %rax, %rsi
    jge     .L_use_neg

    # w = tw[m]
    mov     %rsi, %rax
    shl     $4, %rax          # each complex is 16 bytes (2 doubles)
    add     %r14, %rax        # &tw[m]
    movsd   (%rax), %xmm2     # real part
    movsd   8(%rax), %xmm3    # imag part
    jmp     .L_use_w

.L_use_neg:
    # w = -tw[m - n/2]
    sub     %rax, %rsi        # m - n/2
    mov     %rsi, %rax
    shl     $4, %rax
    add     %r14, %rax
    movsd   (%rax), %xmm2
    movsd   8(%rax), %xmm3
    xorpd   %xmm2, %xmm2?     # (will fix below)
    # Actually need to negate:
    movsd   (%rax), %xmm2
    movsd   8(%rax), %xmm3
    xorpd   .L_neg_mask(%rip), %xmm2   # flip sign bit
    xorpd   .L_neg_mask(%rip), %xmm3

.L_use_w:
    # x[j] = x[2*j], x[2*j+1]
    mov     %rcx, %rax
    shl     $4, %rax          # j*16 (since 2*j*8)
    add     %r13, %rax        # &x[j]
    movsd   (%rax), %xmm4     # real
    movsd   8(%rax), %xmm5    # imag

    # Multiply x[j] * w(m):
    # (a+bi)(c+di) = (ac - bd) + (ad + bc)i
    movsd   %xmm4, %xmm6
    mulsd   %xmm2, %xmm6      # a*c
    movsd   %xmm5, %xmm7
    mulsd   %xmm3, %xmm7      # b*d
    subsd   %xmm7, %xmm6      # real part of product
    addsd   %xmm6, %xmm0      # acc_real += product_real

    movsd   %xmm4, %xmm6
    mulsd   %xmm3, %xmm6      # a*d
    movsd   %xmm5, %xmm7
    mulsd   %xmm2, %xmm7      # b*c
    addsd   %xmm7, %xmm6      # imag part of product
    addsd   %xmm6, %xmm1      # acc_imag += product_imag

    inc     %rcx
    cmp     %r15, %rcx
    jl      .L_j_loop

    # Store result: y[k] = acc
    mov     %rbx, %rax
    shl     $4, %rax
    add     %r12, %rax
    movsd   %xmm0, (%rax)
    movsd   %xmm1, 8(%rax)

    inc     %rbx
    cmp     %r15, %rbx
    jl      .L_k_loop

.L_fft_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.L_neg_mask:
    .quad 0x8000000000000000
    .size fft, .-fft
