# fft.S - iterative radix-2 decimation-in-time FFT, x86-64 SysV, GNU as (AT&T)
#
# void fft(long n, const double *tw, const double *x, double *y)
#
# Computes y_k = sum_j x_j * omega^(jk), omega = exp(-2*pi*i/n),
# with tw[m] = omega^m for 0 <= m < n/2.
#
# Phase 1: copy x into y in bit-reversed order.
# Phase 2: in-place butterflies on y, stage by stage.
#
# Complex values are 16 bytes (re, im). Uses SSE2 only, no calls.

    .text
    .globl  fft
    .type   fft, @function

fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              # r12 = n
    mov     %rsi, %r13              # r13 = tw
    mov     %rdx, %r15              # r15 = x
    mov     %rcx, %r14              # r14 = y

    # ---------------- Phase 1: bit-reversed copy x -> y ----------------
    xor     %ebx, %ebx              # rbx = rev (bit-reversed index of i)
    xor     %ebp, %ebp              # rbp = i
.Lbr:
    cmp     %r12, %rbp
    jge     .Lbr_done

    mov     %rbp, %r8
    shl     $4, %r8
    movupd  (%r15, %r8), %xmm0      # xmm0 = x[i]

    mov     %rbx, %r9
    shl     $4, %r9
    movupd  %xmm0, (%r14, %r9)      # y[rev] = x[i]

    # rev = next bit-reversed counter value
    mov     %r12, %r10
    shr     $1, %r10                # r10 = bit = n/2
.Lrev:
    mov     %rbx, %r11
    and     %r10, %r11
    jz      .Lrev_done
    xor     %r10, %rbx              # clear set bit
    shr     $1, %r10
    jmp     .Lrev
.Lrev_done:
    or      %r10, %rbx              # set the found bit

    inc     %rbp
    jmp     .Lbr
.Lbr_done:

    # ---------------- Phase 2: butterflies ----------------
    mov     $1, %r8                 # r8 = half (butterfly span)
    mov     %r12, %r9
    shr     $1, %r9                 # r9 = step = n / (2*half)

.Lstage:
    cmp     %r12, %r8
    jge     .Ldone                  # while half < n

    xor     %r10d, %r10d            # r10 = block start i
.Lblk:
    cmp     %r12, %r10
    jge     .Lblk_done

    xor     %r11d, %r11d            # r11 = j
.Lin:
    cmp     %r8, %r11
    jge     .Lin_done

    lea     (%r10, %r11), %rax      # a = i + j
    lea     (%rax, %r8), %rdx       # b = a + half
    shl     $4, %rax                # byte offset of a
    shl     $4, %rdx                # byte offset of b

    # twiddle index = j * step, byte offset = *16
    mov     %r11, %rdi
    imul    %r9, %rdi
    shl     $4, %rdi
    movsd   (%r13, %rdi), %xmm2     # wr
    movsd   8(%r13, %rdi), %xmm3    # wi

    movsd   (%r14, %rdx), %xmm0     # br
    movsd   8(%r14, %rdx), %xmm1    # bi

    # v = b * w
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4            # br*wr
    movapd  %xmm1, %xmm5
    mulsd   %xmm3, %xmm5            # bi*wi
    subsd   %xmm5, %xmm4            # vr = br*wr - bi*wi
    mulsd   %xmm3, %xmm0            # br*wi
    mulsd   %xmm2, %xmm1            # bi*wr
    addsd   %xmm0, %xmm1            # vi = br*wi + bi*wr
    unpcklpd %xmm1, %xmm4           # xmm4 = (vr, vi)

    movupd  (%r14, %rax), %xmm6     # u = a
    movapd  %xmm6, %xmm5
    addpd   %xmm4, %xmm5            # u + v
    subpd   %xmm4, %xmm6            # u - v

    movupd  %xmm5, (%r14, %rax)     # y[a] = u + v
    movupd  %xmm6, (%r14, %rdx)     # y[b] = u - v

    inc     %r11
    jmp     .Lin
.Lin_done:
    lea     (%r10, %r8, 2), %r10    # i += 2*half
    jmp     .Lblk
.Lblk_done:
    shr     $1, %r9                 # step /= 2
    shl     $1, %r8                 # half *= 2
    jmp     .Lstage

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   fft, .-fft

    .section .note.GNU-stack,"",@progbits
