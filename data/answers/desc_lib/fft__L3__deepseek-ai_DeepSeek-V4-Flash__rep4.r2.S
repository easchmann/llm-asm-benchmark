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
    sub     $8, %rsp

    # If n == 1, just copy the single complex number
    cmp     $1, %rdi
    jne     .Lfft_not_one
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    jmp     .Lfft_done

.Lfft_not_one:
    # Save n, tw, x, y in callee-saved regs
    mov     %rdi, %r12          # n
    mov     %rsi, %r13          # tw
    mov     %rdx, %r14          # x
    mov     %rcx, %r15          # y

    # Step 1: Bit-reversal permutation of input into y
    xor     %r8d, %r8d          # j = 0 (source index, complex units)
    xor     %r9d, %r9d          # k = 0 (dest index, complex units)
.Lbitrev:
    # copy x[j] -> y[k]
    movsd   (%r14,%r9,8), %xmm0
    movsd   8(%r14,%r9,8), %xmm1
    movsd   %xmm0, (%r15,%r8,8)
    movsd   %xmm1, 8(%r15,%r8,8)

    # next j
    inc     %r9
    # compute next k via bit-reversal
    mov     %r12, %r11
    shr     $1, %r11            # m = n/2
.Lbitrev_inner:
    test    %r11, %r11
    jz      .Lbitrev_done
    mov     %r8, %rax
    and     %r11, %rax
    jz      .Lbitrev_add
    xor     %r11, %r8           # k -= m
    shr     $1, %r11
    jmp     .Lbitrev_inner
.Lbitrev_add:
    add     %r11, %r8
.Lbitrev_done:
    cmp     %r12, %r9
    jl      .Lbitrev

    # Step 2: Iterative FFT butterflies
    # len = 2
    mov     $2, %rbx            # len = 2 (complex units)
.Louter:
    cmp     %r12, %rbx
    jg      .Lfft_done

    # step = len/2
    mov     %rbx, %r10
    shr     $1, %r10            # r10 = step (complex units)

    # twiddle index stride = n / len
    mov     %r12, %rax
    xor     %edx, %edx
    div     %rbx               # rax = n/len
    mov     %rax, %r11         # r11 = tw_stride (complex units)

    # For each start i = 0, step = len, ...
    xor     %r8, %r8           # i = 0 (complex units)
.Louter_start:
    cmp     %r12, %r8
    jge     .Louter_next_len

    # For each j in [0, step)
    xor     %r9, %r9           # j = 0
.Linner:
    cmp     %r10, %r9
    jge     .Linner_done

    # Compute base = i + j (complex units)
    mov     %r8, %rax
    add     %r9, %rax          # base (complex units)
    
    # save base in rcx (we can use rcx since caller-saved)
    mov     %rax, %rcx

    # load u = y[base]
    shl     $4, %rax           # byte offset = base * 16
    movsd   (%r15,%rax), %xmm0   # u_re
    movsd   8(%r15,%rax), %xmm1   # u_im

    # compute tw index = j * tw_stride (complex units)
    mov     %r9, %rax
    imul    %r11, %rax         # in complex units
    shl     $4, %rax           # byte offset
    add     %r13, %rax         # tw pointer + offset
    movsd   (%rax), %xmm2      # tw_re
    movsd   8(%rax), %xmm3     # tw_im

    # load v = y[base+step]
    mov     %rcx, %rax         # base (complex units)
    add     %r10, %rax         # base + step
    shl     $4, %rax           # byte offset
    movsd   (%r15,%rax), %xmm4  # v_re
    movsd   8(%r15,%rax), %xmm5  # v_im

    # multiply v * tw : real = v_re*tw_re - v_im*tw_im, imag = v_re*tw_im + v_im*tw_re
    movsd   %xmm4, %xmm6
    mulsd   %xmm2, %xmm6        # v_re * tw_re
    movsd   %xmm5, %xmm7
    mulsd   %xmm3, %xmm7        # v_im * tw_im
    subsd   %xmm7, %xmm6        # real part product

    movsd   %xmm4, %xmm8
    mulsd   %xmm3, %xmm8        # v_re * tw_im
    movsd   %xmm5, %xmm9
    mulsd   %xmm2, %xmm9        # v_im * tw_re
    addsd   %xmm9, %xmm8        # imag part product

    # y[base] = u + v*tw
    movsd   %xmm0, %xmm10
    addsd   %xmm6, %xmm10
    movsd   %xmm1, %xmm11
    addsd   %xmm8, %xmm11
    mov     %rcx, %rax
    shl     $4, %rax
    movsd   %xmm10, (%r15,%rax)
    movsd   %xmm11, 8(%r15,%rax)

    # y[base+step] = u - v*tw
    movsd   %xmm0, %xmm10
    subsd   %xmm6, %xmm10
    movsd   %xmm1, %xmm11
    subsd   %xmm8, %xmm11
    mov     %rcx, %rax
    add     %r10, %rax
    shl     $4, %rax
    movsd   %xmm10, (%r15,%rax)
    movsd   %xmm11, 8(%r15,%rax)

    inc     %r9
    jmp     .Linner

.Linner_done:
    # i += len
    add     %rbx, %r8
    jmp     .Louter_start

.Louter_next_len:
    shl     $1, %rbx
    jmp     .Louter

.Lfft_done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   fft, .-fft
