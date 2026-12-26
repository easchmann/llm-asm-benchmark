    .text
    .globl  fft
    .type   fft, @function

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
    sub     $8, %rsp          # align stack

    mov     %rdi, %rax         # n
    mov     %rsi, %r12         # tw
    mov     %rdx, %r13         # x
    mov     %rcx, %r14         # y

    test    %rax, %rax
    jz      .Ldone

    # We'll compute using two nested loops.
    # For each k:
    #   sum_re = 0, sum_im = 0
    #   for m=0..n-1:
    #       t_re = x[2m], t_im = x[2m+1]
    #       idx = (m*k) % n
    #       if idx < n/2: w_re = tw[2*idx], w_im = tw[2*idx+1]
    #       else:         w_re = -tw[2*(idx - n/2)], w_im = -tw[2*(idx-n/2)+1]
    #       sum_re += t_re*w_re - t_im*w_im
    #       sum_im += t_re*w_im + t_im*w_re
    #   y[2k]=sum_re, y[2k+1]=sum_im

    mov     %rax, %rbx         # n
    shr     %rbx               # n/2

    xor     %r15, %r15         # k = 0
.Lk_loop:
    cmp     %r15, %rax
    jge     .Lk_loop_end

    # sum_re, sum_im in xmm0, xmm1
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1

    xor     %r8, %r8           # m = 0
.Lm_loop:
    cmp     %r8, %rax
    jge     .Lm_loop_end

    # load x[2m], x[2m+1]
    mov     %r8, %r9
    shl     $1, %r9            # 2m
    lea     (%r13,%r9,8), %r10 # address of x[2m]
    movsd   (%r10), %xmm2      # t_re
    movsd   8(%r10), %xmm3     # t_im

    # compute idx = (m*k) % n
    mov     %r8, %rcx          # m
    imul    %r15, %rcx         # m*k
    xor     %rdx, %rdx
    div     %rax               # rdx = remainder = idx
    mov     %rdx, %r11         # idx

    # get tw
    cmp     %rbx, %r11         # idx < n/2?
    jl      .Luse_pos
    sub     %rbx, %r11         # idx - n/2
    mov     %r11, %r9
    shl     $1, %r9
    lea     (%r12,%r9,8), %r10
    movsd   (%r10), %xmm4
    movsd   8(%r10), %xmm5
    xorpd   %xmm6, %xmm6
    subsd   %xmm4, %xmm6       # -w_re
    movapd  %xmm6, %xmm4
    xorpd   %xmm6, %xmm6
    subsd   %xmm5, %xmm6       # -w_im
    movapd  %xmm6, %xmm5
    jmp     .Lhave_w
.Luse_pos:
    mov     %r11, %r9
    shl     $1, %r9
    lea     (%r12,%r9,8), %r10
    movsd   (%r10), %xmm4      # w_re
    movsd   8(%r10), %xmm5     # w_im
.Lhave_w:

    # sum_re += t_re*w_re - t_im*w_im
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6       # t_re*w_re
    movapd  %xmm3, %xmm7
    mulsd   %xmm5, %xmm7       # t_im*w_im
    subsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm0

    # sum_im += t_re*w_im + t_im*w_re
    movapd  %xmm2, %xmm6
    mulsd   %xmm5, %xmm6       # t_re*w_im
    movapd  %xmm3, %xmm7
    mulsd   %xmm4, %xmm7       # t_im*w_re
    addsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm1

    inc     %r8
    jmp     .Lm_loop
.Lm_loop_end:

    # store y[2k], y[2k+1]
    mov     %r15, %r9
    shl     $1, %r9
    lea     (%r14,%r9,8), %r10
    movsd   %xmm0, (%r10)
    movsd   %xmm1, 8(%r10)

    inc     %r15
    jmp     .Lk_loop
.Lk_loop_end:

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
