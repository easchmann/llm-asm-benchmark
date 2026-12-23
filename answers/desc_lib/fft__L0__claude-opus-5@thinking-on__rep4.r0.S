    .text
    .globl  fft
    .type   fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#          rdi      rsi               rdx              rcx
fft:
    push    %rbx
    push    %r12
    push    %r13

#-------------------------------------------------------------------
# bit-reversal copy: y[rev(i)] = x[i]
#   r9  = 2*rev(i)   (index in doubles)
#   r10 = remaining count
#   r11 = running pointer into x
#   rax = scratch (mask, doubled)
#-------------------------------------------------------------------
    xor     %r9d, %r9d
    mov     %rdi, %r10
    mov     %rdx, %r11
.Lbr_loop:
    vmovupd (%r11), %xmm0
    vmovupd %xmm0, (%rcx,%r9,8)
    add     $16, %r11
    mov     %rdi, %rax              # mask = 2*(n/2) = n
.Lbr_inc:
    test    %rax, %r9
    jz      .Lbr_inc_done
    xor     %rax, %r9
    shr     $1, %rax
    jmp     .Lbr_inc
.Lbr_inc_done:
    xor     %rax, %r9
    dec     %r10
    jnz     .Lbr_loop

    cmp     $1, %rdi
    je      .Ldone                  # n == 1 : nothing else to do

#-------------------------------------------------------------------
# stage len = 2 : half = 1, single twiddle w = tw[0], tw[1]
#-------------------------------------------------------------------
    vbroadcastsd (%rsi), %ymm4              # wr in all lanes
    vbroadcastsd 8(%rsi), %ymm5             # wi in all lanes

    mov     %rdi, %r10
    shr     $1, %r10                        # count = n/2 butterflies
    mov     %rcx, %r11
    cmp     $2, %r10
    jb      .Llen2_tail

.Llen2_loop:
    vmovupd (%r11), %ymm0                   # [a0r a0i b0r b0i]
    vmovupd 32(%r11), %ymm1                 # [a1r a1i b1r b1i]
    vperm2f128 $0x20, %ymm1, %ymm0, %ymm6   # A = [a0 a1]
    vperm2f128 $0x31, %ymm1, %ymm0, %ymm7   # B = [b0 b1]
    vpermilpd $0x5, %ymm7, %ymm8            # swapped B
    vmulpd  %ymm4, %ymm7, %ymm2             # wr*B
    vmulpd  %ymm5, %ymm8, %ymm3             # wi*swap(B)
    vaddsubpd %ymm3, %ymm2, %ymm2           # t = [tr ti tr ti]
    vaddpd  %ymm2, %ymm6, %ymm0             # a' = a + t
    vsubpd  %ymm2, %ymm6, %ymm1             # b' = a - t
    vperm2f128 $0x20, %ymm1, %ymm0, %ymm2
    vperm2f128 $0x31, %ymm1, %ymm0, %ymm3
    vmovupd %ymm2, (%r11)
    vmovupd %ymm3, 32(%r11)
    add     $64, %r11
    sub     $2, %r10
    cmp     $2, %r10
    jae     .Llen2_loop

.Llen2_tail:
    test    %r10, %r10
    jz      .Lstages_init
    vmovupd (%r11), %xmm6                   # a
    vmovupd 16(%r11), %xmm7                 # b
    vpermilpd $0x1, %xmm7, %xmm8
    vmulpd  %xmm4, %xmm7, %xmm2
    vmulpd  %xmm5, %xmm8, %xmm3
    vaddsubpd %xmm3, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm6, %xmm0
    vsubpd  %xmm2, %xmm6, %xmm1
    vmovupd %xmm0, (%r11)
    vmovupd %xmm1, 16(%r11)

#-------------------------------------------------------------------
# stages len = 4, 8, ... , n   (half >= 2, so j runs in pairs)
#   r8  = len
#   r9  = half in bytes  (16*half = 8*len)
#   r10 = twiddle stride in bytes (16*step)
#   r12 = len in bytes
#   r13 = block base pointer
#   rbx = end of y
#   r11 = a pointer, rax = twiddle pointer, rdx = j-pair counter
#-------------------------------------------------------------------
.Lstages_init:
    cmp     $4, %rdi
    jb      .Ldone

    mov     %rdi, %rbx
    shl     $4, %rbx
    add     %rcx, %rbx                      # y_end = y + 16*n

    mov     $4, %r8                         # len = 4
    mov     %rdi, %r10
    shr     $2, %r10                        # step = n/4
    shl     $4, %r10                        # -> bytes

.Lstage_loop:
    mov     %r8, %r9
    shl     $3, %r9                         # half_bytes = 8*len
    mov     %r8, %r12
    shl     $4, %r12                        # len_bytes = 16*len
    mov     %rcx, %r13

.Ls_loop:
    mov     %r13, %r11                      # a = y + 16*s
    mov     %rsi, %rax                      # tw
    mov     %r9, %rdx
    shr     $5, %rdx                        # half/2 iterations

.Lj_loop:
    vmovupd (%rax), %xmm2                   # [w0r w0i]
    vinsertf128 $1, (%rax,%r10), %ymm2, %ymm2   # [w0r w0i w1r w1i]
    vmovddup %ymm2, %ymm4                   # [w0r w0r w1r w1r]
    vpermilpd $0xF, %ymm2, %ymm5            # [w0i w0i w1i w1i]
    vmovupd (%r11,%r9), %ymm7               # B = [b0r b0i b1r b1i]
    vmovupd (%r11), %ymm6                   # A = [a0r a0i a1r a1i]
    vpermilpd $0x5, %ymm7, %ymm8            # swapped B
    vmulpd  %ymm4, %ymm7, %ymm0             # wr*B
    vmulpd  %ymm5, %ymm8, %ymm1             # wi*swap(B)
    vaddsubpd %ymm1, %ymm0, %ymm0           # t = [tr ti tr ti]
    vaddpd  %ymm0, %ymm6, %ymm1             # a' = a + t
    vsubpd  %ymm0, %ymm6, %ymm0             # b' = a - t
    vmovupd %ymm1, (%r11)
    vmovupd %ymm0, (%r11,%r9)
    lea     (%rax,%r10,2), %rax             # tw += 2*step
    add     $32, %r11                       # next two j
    dec     %rdx
    jnz     .Lj_loop

    add     %r12, %r13
    cmp     %rbx, %r13
    jb      .Ls_loop

    shl     $1, %r8                         # len *= 2
    shr     $1, %r10                        # step /= 2
    cmp     %rdi, %r8
    jbe     .Lstage_loop

.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
