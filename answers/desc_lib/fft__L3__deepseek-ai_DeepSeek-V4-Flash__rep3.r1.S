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
    # Allocate stack buffer for bit-reversed indices (8*n bytes)
    mov     %r8, %rax
    shl     $3, %rax
    sub     %rax, %rsp
    mov     %rsp, %r12        # r12 = bit-reversal buffer

    # Generate bit-reversal indices
    xor     %ecx, %ecx        # i = 0
.Lbitrev:
    mov     %rcx, %rax
    xor     %edx, %edx        # reversed = 0
    mov     %r8, %rbx        # n
    # Compute bit reversal using n bits
.Lbitrevloop:
    # Check if this is a power of 2, handle only n bits
    test    $1, %rax
    jz      .Lbitzero
    # reversed |= (n/2 >> bit_position)
    mov     %r8, %r13
    shr     $1, %r13         # n/2
    mov     %r13, %r14
    # shift right by (bits_processed)
    mov     %rbx, %r15
    shr     $1, %r15        # remaining bits count - 1
    sub     %r15, %r14
    # r14 now = n/2 >> (bits_processed)
    or      %r14, %rdx
.Lbitzero:
    shr     $1, %rax
    shr     $1, %rbx
    test    %rbx, %rbx
    jnz     .Lbitrevloop
    mov     %rdx, (%r12,%rcx,8)
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lbitrev

    # Copy x to y in bit-reversed order
    xor     %ecx, %ecx        # i = 0
.Lcopy:
    mov     (%r12,%rcx,8), %rax   # bit-reversed index
    shl     $4, %rax              # 16 * index (2 doubles)
    movsd   (%r10,%rax), %xmm0
    movsd   8(%r10,%rax), %xmm1
    shl     $4, %rcx
    movsd   %xmm0, (%r11,%rcx)
    movsd   %xmm1, 8(%r11,%rcx)
    shr     $4, %rcx
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lcopy

    # Butterfly stages
    mov     $1, %r14          # size = 1
.Lstage:
    mov     %r14, %r15
    shl     $1, %r15          # 2*size
    xor     %ecx, %ecx        # j = 0 (group index)

.Lbutterfly_group:
    # For this group, process k = 0..size-1
    xor     %ebx, %ebx        # k = 0
    mov     %r14, %r13        # size
    # Calculate base offset for group j
    mov     %rcx, %rax
    imul    %r15, %rax        # j * 2*size
    shl     $3, %rax          # * 8 (doubles)
    lea     (%r11,%rax), %rsi # base pointer for this group

.Lkloop:
    # Verify bounds: j * 2*size + k + size < n
    mov     %rcx, %rax
    imul    %r15, %rax        # j * 2*size
    add     %rbx, %rax
    add     %r14, %rax        # + size
    cmp     %r8, %rax
    jge     .Lskip_butterfly

    # load tw[k]
    shl     $4, %rbx          # 16*k
    movsd   (%r9,%rbx), %xmm0   # tw_re
    movsd   8(%r9,%rbx), %xmm1  # tw_im
    shr     $4, %rbx

    # load u = y[j*2*size + k]
    mov     %rbx, %rax
    shl     $3, %rax          # * 8
    movsd   (%rsi,%rax), %xmm2   # u_re
    movsd   8(%rsi,%rax), %xmm3  # u_im

    # load v = y[j*2*size + k + size]
    mov     %r14, %rax
    shl     $3, %rax          # size * 8
    add     %rbx, %rax
    movsd   (%rsi,%rax), %xmm4   # v_re
    movsd   8(%rsi,%rax), %xmm5  # v_im

    # v * tw
    movsd   %xmm4, %xmm6
    mulsd   %xmm0, %xmm6      # v_re * tw_re
    movsd   %xmm5, %xmm7
    mulsd   %xmm1, %xmm7      # v_im * tw_im
    subsd   %xmm7, %xmm6      # v_re*tw_re - v_im*tw_im

    movsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7      # v_re * tw_im
    movsd   %xmm5, %xmm8
    mulsd   %xmm0, %xmm8      # v_im * tw_re
    addsd   %xmm8, %xmm7      # v_re*tw_im + v_im*tw_re

    # u ± v*tw
    movsd   %xmm2, %xmm8
    addsd   %xmm6, %xmm8      # u_re + v_re
    movsd   %xmm3, %xmm9
    addsd   %xmm7, %xmm9      # u_im + v_im
    movsd   %xmm2, %xmm10
    subsd   %xmm6, %xmm10     # u_re - v_re
    movsd   %xmm3, %xmm11
    subsd   %xmm7, %xmm11     # u_im - v_im

    # store results
    mov     %rbx, %rax
    shl     $3, %rax
    movsd   %xmm8, (%rsi,%rax)
    movsd   %xmm9, 8(%rsi,%rax)
    mov     %r14, %rax
    shl     $3, %rax
    add     %rbx, %rax
    movsd   %xmm10, (%rsi,%rax)
    movsd   %xmm11, 8(%rsi,%rax)

.Lskip_butterfly:
    inc     %rbx              # k++
    cmp     %r13, %rbx
    jl      .Lkloop

    inc     %rcx              # j++
    # total groups = n / (2*size)
    mov     %r8, %rax
    xor     %edx, %edx
    mov     %r15, %r13        # 2*size
    div     %r13
    cmp     %rax, %rcx
    jl      .Lbutterfly_group

    # next stage
    mov     %r15, %r14        # size *= 2
    cmp     %r8, %r14
    jl      .Lstage

    # Restore stack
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
