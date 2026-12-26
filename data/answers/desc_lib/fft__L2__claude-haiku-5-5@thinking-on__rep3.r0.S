# void fft(long n, const double *tw, const double *x, double *y)
# In-place iterative radix-2 DIT FFT on y, using bit-reversed copy of x.
# Forward transform: y_k = sum_j x_j * exp(-2*pi*i*j*k/n).
# Uses only caller-saved SSE2 scalar registers plus rbx, rbp, r12-r15 (saved).
#
# Register map after prologue:
#   r8  = n
#   r9  = tw
#   r11 = y (output base)
#   r10 = x (only used during bit-reversed copy)
#   r12 = j (bit-reversed counter) / k (inner butterfly index)
#   r13 = i (copy index)
#   rbx = k-temp (copy) / block start index (butterflies)
#   r14 = len
#   r15 = half = len/2
#   rbp = stride = n/len

    .text
    .globl fft
    .type  fft, @function

fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8               # n
    mov     %rsi, %r9               # tw
    mov     %rdx, %r10              # x
    mov     %rcx, %r11              # y

    # ---- Bit-reversed copy: y[i] = x[rev(i)] ----
    xor     %r12, %r12              # j = 0 (bit-reversed counter)
    xor     %r13, %r13              # i = 0
.Lcopy:
    cmp     %r8, %r13
    jge     .Lcopy_done

    mov     %r12, %rax
    shl     $4, %rax                # byte offset of x[j]
    movups  (%r10,%rax), %xmm0
    mov     %r13, %rax
    shl     $4, %rax                # byte offset of y[i]
    movups  %xmm0, (%r11,%rax)

    # advance bit-reversed counter j
    mov     %r8, %rbx
    shr     $1, %rbx                # k = n >> 1
.Linc:
    test    %rbx, %r12              # ZF set if (j & k) == 0
    jz      .Linc_done
    xor     %rbx, %r12              # j ^= k
    shr     $1, %rbx                # k >>= 1
    jmp     .Linc
.Linc_done:
    or      %rbx, %r12              # j |= k
    inc     %r13
    jmp     .Lcopy
.Lcopy_done:

    # ---- Butterfly stages ----
    mov     $2, %r14                # len = 2
    mov     $1, %r15                # half = 1
    mov     %r8, %rbp
    shr     $1, %rbp                # stride = n / 2
.Lstage:
    cmp     %r8, %r14
    jg      .Lstage_done

    xor     %rbx, %rbx              # block start i = 0
.Lblock:
    cmp     %r8, %rbx
    jge     .Lblock_done

    xor     %r12, %r12              # k = 0
.Lbf:
    cmp     %r15, %r12
    jge     .Lbf_done

    # w = tw[k * stride]
    mov     %r12, %rax
    imul    %rbp, %rax
    shl     $4, %rax
    movsd   (%r9,%rax), %xmm0       # wr
    movsd   8(%r9,%rax), %xmm1      # wi

    # rdi = byte offset of a = y[i+k]
    # rsi = byte offset of b = y[i+k+half]
    mov     %rbx, %rdi
    add     %r12, %rdi
    mov     %rdi, %rsi
    add     %r15, %rsi
    shl     $4, %rdi
    shl     $4, %rsi

    # b = (xmm2, xmm3)
    movsd   (%r11,%rsi), %xmm2      # br
    movsd   8(%r11,%rsi), %xmm3     # bi

    # v = b * w
    movapd  %xmm2, %xmm4
    mulsd   %xmm0, %xmm4            # br*wr
    movapd  %xmm3, %xmm5
    mulsd   %xmm1, %xmm5            # bi*wi
    subsd   %xmm5, %xmm4            # vr = br*wr - bi*wi
    mulsd   %xmm1, %xmm2            # br*wi
    mulsd   %xmm0, %xmm3            # bi*wr
    addsd   %xmm3, %xmm2            # vi = br*wi + bi*wr

    # u = a = (xmm6, xmm7)
    movsd   (%r11,%rdi), %xmm6      # ur
    movsd   8(%r11,%rdi), %xmm7     # ui

    # y[i+k] = u + v
    movapd  %xmm6, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm8, (%r11,%rdi)
    movapd  %xmm7, %xmm8
    addsd   %xmm2, %xmm8
    movsd   %xmm8, 8(%r11,%rdi)

    # y[i+k+half] = u - v
    subsd   %xmm4, %xmm6
    movsd   %xmm6, (%r11,%rsi)
    subsd   %xmm2, %xmm7
    movsd   %xmm7, 8(%r11,%rsi)

    inc     %r12
    jmp     .Lbf
.Lbf_done:
    add     %r14, %rbx              # i += len
    jmp     .Lblock
.Lblock_done:

    shl     $1, %r14                # len *= 2
    mov     %r14, %r15
    shr     $1, %r15                # half = len / 2
    shr     $1, %rbp                # stride = n / len
    jmp     .Lstage
.Lstage_done:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   fft, .-fft

    .section .note.GNU-stack,"",@progbits
