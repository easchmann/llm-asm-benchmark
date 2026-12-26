    .text
    .globl  fft
    .type   fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
# Direct DFT: y[k] = sum_j x[j] * w(j*k mod n)

fft:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %r15         # n
    mov     %rsi, %r12         # tw
    mov     %rdx, %r13         # x
    mov     %rcx, %r14         # y

    # Special case n == 1
    cmp     $1, %r15
    jne     .Lgeneral_case

    # n == 1: y[0] = x[0] * 1.0 + 0i  (just copy)
    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   %xmm0, (%r14)
    movsd   %xmm1, 8(%r14)
    jmp     .Ldone

.Lgeneral_case:
    # n/2
    mov     %r15, %rbx
    shr     %rbx

    xor     %r10, %r10         # k = 0
.Lk_loop:
    cmp     %r15, %r10
    jge     .Lk_loop_done

    # sum_re = 0, sum_im = 0
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1

    xor     %r11, %r11         # j = 0
.Lj_loop:
    cmp     %r15, %r11
    jge     .Lj_loop_done

    # Load x[2j], x[2j+1]
    mov     %r11, %rax
    shl     $1, %rax
    lea     (%r13,%rax,8), %rsi
    movsd   (%rsi), %xmm2       # x_re
    movsd   8(%rsi), %xmm3      # x_im

    # Compute idx = (j*k) % n
    mov     %r11, %rax
    imul    %r10, %rax
    xor     %rdx, %rdx
    div     %r15
    mov     %rdx, %rcx          # idx

    # Determine tw sign and index
    cmp     %rbx, %rcx
    jl      .Luse_pos

    # negative case
    sub     %rbx, %rcx
    mov     %rcx, %rax
    shl     $1, %rax
    lea     (%r12,%rax,8), %rsi
    movsd   (%rsi), %xmm4
    movsd   8(%rsi), %xmm5
    xorpd   %xmm6, %xmm6
    subsd   %xmm4, %xmm6
    movapd  %xmm6, %xmm4
    xorpd   %xmm6, %xmm6
    subsd   %xmm5, %xmm6
    movapd  %xmm6, %xmm5
    jmp     .Lhave_w

.Luse_pos:
    mov     %rcx, %rax
    shl     $1, %rax
    lea     (%r12,%rax,8), %rsi
    movsd   (%rsi), %xmm4
    movsd   8(%rsi), %xmm5

.Lhave_w:
    # sum_re += x_re*w_re - x_im*w_im
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6
    movapd  %xmm3, %xmm7
    mulsd   %xmm5, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm0

    # sum_im += x_re*w_im + x_im*w_re
    movapd  %xmm2, %xmm6
    mulsd   %xmm5, %xmm6
    movapd  %xmm3, %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm1

    inc     %r11
    jmp     .Lj_loop

.Lj_loop_done:
    # store y[2k], y[2k+1]
    mov     %r10, %rax
    shl     $1, %rax
    lea     (%r14,%rax,8), %rdi
    movsd   %xmm0, (%rdi)
    movsd   %xmm1, 8(%rdi)

    inc     %r10
    jmp     .Lk_loop

.Lk_loop_done:
.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   fft, .-fft
