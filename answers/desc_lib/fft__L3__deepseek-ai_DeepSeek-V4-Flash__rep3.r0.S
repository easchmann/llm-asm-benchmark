    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y

fft:
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbx
    sub     $8, %rsp          # alignment

    mov     %rdi, %r8         # n
    mov     %rsi, %r9         # tw
    mov     %rdx, %r10        # x
    mov     %rcx, %r11        # y

    # Check if n == 1
    cmp     $1, %r8
    jne     .Lgeneral

    # n == 1: y[0] = x[0], y[1] = x[1]
    movsd   (%r10), %xmm0
    movsd   %xmm0, (%r11)
    movsd   8(%r10), %xmm0
    movsd   %xmm0, 8(%r11)
    jmp     .Ldone

.Lgeneral:
    # We'll implement the iterative Cooley-Tukey FFT
    # using the bit-reversal permutation, then butterflies.

    # Allocate stack buffer for bit-reversed indices
    mov     %r8, %rax
    shl     $3, %rax          # 8*n bytes
    sub     %rax, %rsp
    mov     %rsp, %r12        # r12 = bit-reversal buffer (long*)

    # Generate bit-reversal indices
    xor     %ecx, %ecx        # i = 0
    mov     %r8, %r13         # n
.Lbitrev:
    mov     %rcx, %rax
    # compute bit-reversed value of rax (for n bits, where n is power of 2)
    xor     %edx, %edx        # reversed
    mov     %r13, %rbx        # n_temp
    mov     %r13, %r14        # copy of n
    shr     $1, %r14
    mov     %r14, %r15        # n/2
.Lbitrevloop:
    test    $1, %rax
    jz      .Lbitzero
    or      %r15, %rdx
.Lbitzero:
    shr     $1, %rax
    shr     $1, %r15
    test    %rbx, %rbx
    shr     $1, %rbx
    jnz     .Lbitrevloop
    mov     %rdx, (%r12,%rcx,8)
    add     $1, %rcx
    cmp     %r13, %rcx
    jl      .Lbitrev

    # Copy x to y in bit-reversed order
    mov     %r13, %rcx        # i = 0
.Lcopy:
    mov     (%r12,%rcx,8), %rax   # index
    shl     $4, %rax              # 16*index (2 doubles)
    movsd   (%r10,%rax), %xmm0
    movsd   8(%r10,%rax), %xmm1
    shl     $4, %rcx
    movsd   %xmm0, (%r11,%rcx)
    movsd   %xmm1, 8(%r11,%rcx)
    shr     $4, %rcx
    add     $1, %rcx
    cmp     %r13, %rcx
    jl      .Lcopy

    # Butterfly stages: size = 1,2,4,...,n/2
    mov     $1, %r14          # size = 1
.Lstage:
    mov     %r14, %r15
    shl     $1, %r15          # 2*size
    xor     %ecx, %ecx        # j = 0
.Lbutterfly_group:
    # For k = 0..size-1
    xor     %ebx, %ebx        # k = 0
    mov     %r14, %r13        # size
    imul    %rcx, %r15, %rax  # j*2*size
    lea     (%r11,%rax,8), %rsi   # base pointer for this group
    mov     %r9, %rdi         # tw
    # k loop
.Lkloop:
    # Compute index: (2*size + k)*2 elements offset
    mov     %r15, %rax
    add     %rbx, %rax
    shl     $4, %rax          # 16 * (2*size + k)
    # tw[k] = (cos,sin)
    shl     $4, %rbx          # 16*k
    movsd   (%rdi,%rbx), %xmm0   # tw_re
    movsd   8(%rdi,%rbx), %xmm1  # tw_im
    shr     $4, %rbx

    # y[j*2*size + k] = u
    movsd   (%rsi,%rbx,8), %xmm2   # u_re
    movsd   8(%rsi,%rbx,8), %xmm3  # u_im

    # y[j*2*size + k + size] = v
    mov     %r14, %rax
    shl     $3, %rax
    add     %rbx, %rax
    movsd   (%rsi,%rax,8), %xmm4   # v_re
    movsd   8(%rsi,%rax,8), %xmm5  # v_im

    # v * tw = (v_re*tw_re - v_im*tw_im, v_re*tw_im + v_im*tw_re)
    movsd   %xmm4, %xmm6
    mulsd   %xmm0, %xmm6
    movsd   %xmm5, %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6      # v_re*tw_re - v_im*tw_im
    movsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm5, %xmm8
    mulsd   %xmm0, %xmm8
    addsd   %xmm8, %xmm7      # v_re*tw_im + v_im*tw_re

    # u+v and u-v
    movsd   %xmm2, %xmm8
    addsd   %xmm6, %xmm8      # u_re + v_re
    movsd   %xmm3, %xmm9
    addsd   %xmm7, %xmm9      # u_im + v_im
    movsd   %xmm2, %xmm10
    subsd   %xmm6, %xmm10     # u_re - v_re
    movsd   %xmm3, %xmm11
    subsd   %xmm7, %xmm11     # u_im - v_im

    # store results
    movsd   %xmm8, (%rsi,%rbx,8)
    movsd   %xmm9, 8(%rsi,%rbx,8)
    mov     %r14, %rax
    shl     $3, %rax
    add     %rbx, %rax
    movsd   %xmm10, (%rsi,%rax,8)
    movsd   %xmm11, 8(%rsi,%rax,8)

    add     $1, %rbx
    cmp     %r13, %rbx
    jl      .Lkloop

    add     $1, %rcx
    # Determine total number of groups = n / (2*size)
    mov     %r8, %rax
    xor     %edx, %edx
    mov     %r15, %r13        # 2*size
    div     %r13
    cmp     %rax, %rcx
    jl      .Lbutterfly_group

    # next stage
    mov     %r15, %r14        # size = 2*size
    cmp     %r8, %r14
    jl      .Lstage

    # Free stack
    mov     %rbp, %rsp

.Ldone:
    pop     %rbx
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
    .size fft, .-fft
