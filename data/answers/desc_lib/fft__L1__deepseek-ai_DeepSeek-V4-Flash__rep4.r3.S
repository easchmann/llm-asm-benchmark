    .text
    .globl  fft
    .type   fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
# Direct DFT computation: y[k] = sum_j x[j] * w(j*k mod n)

fft:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp          # align stack, save n at -24(%rbp)

    mov     %rdi, -24(%rbp)    # save n
    mov     %rsi, %r12         # tw
    mov     %rdx, %r13         # x
    mov     %rcx, %r14         # y

    mov     -24(%rbp), %rax
    test    %rax, %rax
    jz      .Ldone

    # n/2 in %rbx
    mov     %rax, %rbx
    shr     %rbx               # n/2

    xor     %r15, %r15         # k = 0
.Lk_loop:
    mov     -24(%rbp), %rax
    cmp     %r15, %rax
    jge     .Lk_loop_body
    jmp     .Lk_loop_end

.Lk_loop_body:
    # Initialize sum_re = 0, sum_im = 0
    xorpd   %xmm0, %xmm0       # sum_re
    xorpd   %xmm1, %xmm1       # sum_im

    xor     %r8, %r8           # j = 0
.Lj_loop:
    mov     -24(%rbp), %rax
    cmp     %r8, %rax
    jge     .Lj_loop_body
    jmp     .Lj_loop_end

.Lj_loop_body:
    # Load x[2j], x[2j+1] into xmm2 (re), xmm3 (im)
    mov     %r8, %r9
    shl     $1, %r9            # 2j
    lea     (%r13,%r9,8), %r10
    movsd   (%r10), %xmm2      # x_re
    movsd   8(%r10), %xmm3     # x_im

    # Compute idx = (j*k) % n
    mov     %r8, %rax
    imul    %r15, %rax         # j*k
    xor     %rdx, %rdx
    mov     -24(%rbp), %rcx
    div     %rcx               # rdx = remainder = idx
    mov     %rdx, %r11         # idx

    # Compute tw index: if idx < n/2 use tw[idx], else -tw[idx - n/2]
    cmp     %rbx, %r11
    jl      .Luse_pos
    # Negative case: idx >= n/2
    sub     %rbx, %r11         # idx - n/2
    mov     %r11, %r9
    shl     $1, %r9
    lea     (%r12,%r9,8), %r10
    movsd   (%r10), %xmm4      # w_re
    movsd   8(%r10), %xmm5     # w_im
    # Negate both
    xorpd   %xmm6, %xmm6
    subsd   %xmm4, %xmm6
    movapd  %xmm6, %xmm4
    xorpd   %xmm6, %xmm6
    subsd   %xmm5, %xmm6
    movapd  %xmm6, %xmm5
    jmp     .Lhave_w

.Luse_pos:
    mov     %r11, %r9
    shl     $1, %r9
    lea     (%r12,%r9,8), %r10
    movsd   (%r10), %xmm4      # w_re
    movsd   8(%r10), %xmm5     # w_im

.Lhave_w:
    # sum_re += x_re*w_re - x_im*w_im
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6       # x_re*w_re
    movapd  %xmm3, %xmm7
    mulsd   %xmm5, %xmm7       # x_im*w_im
    subsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm0

    # sum_im += x_re*w_im + x_im*w_re
    movapd  %xmm2, %xmm6
    mulsd   %xmm5, %xmm6       # x_re*w_im
    movapd  %xmm3, %xmm7
    mulsd   %xmm4, %xmm7       # x_im*w_re
    addsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm1

    inc     %r8
    jmp     .Lj_loop

.Lj_loop_end:
    # Store y[2k], y[2k+1]
    mov     %r15, %r9
    shl     $1, %r9
    lea     (%r14,%r9,8), %r10
    movsd   %xmm0, (%r10)
    movsd   %xmm1, 8(%r10)

    inc     %r15
    jmp     .Lk_loop

.Lk_loop_end:

.Ldone:
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   fft, .-fft
