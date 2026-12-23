    .text
    .globl  fft
    .type   fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
#
# Step 1: copy x into y in bit-reversed order.
# Step 2: for len = 2, 4, ..., n:
#           half = len/2, step = n/len
#           for each block start i (multiple of len), for k in [0, half):
#             w = tw[k*step]
#             u = y[i+k]; v = y[i+k+half] * w
#             y[i+k] = u+v; y[i+k+half] = u-v

fft:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    # ---- Step 1: bit-reversal permutation copy ----
    xor     %r9d, %r9d              # rev = 0
    xor     %r10d, %r10d            # j = 0
br_top:
    cmp     %rdi, %r10
    jge     br_done
    # y[rev] = x[j]
    mov     %r10, %rax
    shl     $4, %rax
    movsd   (%rdx,%rax), %xmm0
    movsd   8(%rdx,%rax), %xmm1
    mov     %r9, %rax
    shl     $4, %rax
    movsd   %xmm0, (%rcx,%rax)
    movsd   %xmm1, 8(%rcx,%rax)
    # rev = next bit-reversed counter value
    mov     %rdi, %r11
    shr     $1, %r11                # bit = n >> 1
inc_top:
    test    %r9, %r11
    jz      inc_end
    xor     %r11, %r9               # rev ^= bit
    shr     $1, %r11                # bit >>= 1
    jmp     inc_top
inc_end:
    or      %r11, %r9               # rev |= bit
    inc     %r10
    jmp     br_top
br_done:

    # ---- Step 2: butterfly stages ----
    mov     $2, %r8                 # len = 2
    mov     %rdi, %r10
    shr     $1, %r10                # step = n / 2
stage_top:
    cmp     %rdi, %r8
    jg      all_done                # len > n: finished
    mov     %r8, %r9
    shr     $1, %r9                 # half = len / 2
    xor     %r11d, %r11d            # i = 0
block_top:
    cmp     %rdi, %r11
    jge     stage_next              # i >= n: next stage
    xor     %eax, %eax              # k = 0
k_top:
    cmp     %r9, %rax
    jge     block_end               # k >= half: next block

    # w = tw[k*step]
    mov     %rax, %rbx
    imul    %r10, %rbx
    shl     $4, %rbx
    movsd   (%rsi,%rbx), %xmm0      # wr
    movsd   8(%rsi,%rbx), %xmm1     # wi

    # r12 = byte offset of a = y[i+k]
    # r14 = byte offset of b = y[i+k+half]
    lea     (%r11,%rax), %r12
    shl     $4, %r12
    mov     %r9, %r13
    shl     $4, %r13
    lea     (%r12,%r13), %r14

    movsd   (%rcx,%r12), %xmm2      # ur
    movsd   8(%rcx,%r12), %xmm3     # ui
    movsd   (%rcx,%r14), %xmm4      # ar
    movsd   8(%rcx,%r14), %xmm5     # ai

    # v = b * w
    # vr = ar*wr - ai*wi
    movapd  %xmm4, %xmm6
    mulsd   %xmm0, %xmm6            # ar*wr
    movapd  %xmm5, %xmm7
    mulsd   %xmm1, %xmm7            # ai*wi
    subsd   %xmm7, %xmm6            # xmm6 = vr
    # vi = ar*wi + ai*wr
    mulsd   %xmm1, %xmm4            # ar*wi
    mulsd   %xmm0, %xmm5            # ai*wr
    addsd   %xmm4, %xmm5            # xmm5 = vi

    # butterfly
    movapd  %xmm2, %xmm8
    addsd   %xmm6, %xmm8            # ur + vr
    subsd   %xmm6, %xmm2            # ur - vr
    movapd  %xmm3, %xmm9
    addsd   %xmm5, %xmm9            # ui + vi
    subsd   %xmm5, %xmm3            # ui - vi

    movsd   %xmm8, (%rcx,%r12)
    movsd   %xmm9, 8(%rcx,%r12)
    movsd   %xmm2, (%rcx,%r14)
    movsd   %xmm3, 8(%rcx,%r14)

    inc     %rax
    jmp     k_top

block_end:
    add     %r8, %r11               # i += len
    jmp     block_top

stage_next:
    shl     $1, %r8                 # len *= 2
    shr     $1, %r10                # step /= 2
    jmp     stage_top

all_done:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   fft, .-fft

    .section .note.GNU-stack,"",@progbits
