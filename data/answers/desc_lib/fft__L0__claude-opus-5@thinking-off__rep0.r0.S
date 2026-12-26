    .text
    .globl  fft
    .type   fft, @function
    .p2align 4

# ============================================================
#  void fft(long n, const double *tw, const double *x, double *y)
#           rdi = n
#           rsi = tw
#           rdx = x
#           rcx = y
#
#  Iterative radix-2 decimation-in-time FFT:
#    1) bit-reversed copy x -> y
#    2) stage len = 2   (trivial twiddle 1+0i)
#    3) stages len = 4 .. n, two complex butterflies per
#       iteration using 256-bit AVX registers.
# ============================================================
fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    cmp     $1, %rdi
    jg      .Lbitrev

# ---- n == 1 : copy the single complex value, no stages ----
    movsd   (%rdx),  %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    jmp     .Ldone

# ============================================================
#  Bit-reversed copy:  y[r] = x[i],  r = reverse(i) in "bits".
#  i counts up normally; r is maintained in bit-reversed order
#  by propagating a carry from the high bit downwards.
# ============================================================
    .p2align 4
.Lbitrev:
    xor     %rax, %rax              # i (complex index)
    xor     %r8,  %r8               # r (complex index)
    mov     %rdi, %r9
    shr     $1,   %r9               # high-bit mask = n/2

    .p2align 4
.Lbr_loop:
    mov     %rax, %r10
    shl     $4,   %r10              # 16*i
    mov     %r8,  %r11
    shl     $4,   %r11              # 16*r
    movupd  (%rdx,%r10), %xmm0      # x[2i], x[2i+1]
    movupd  %xmm0, (%rcx,%r11)      # -> y[2r], y[2r+1]

    inc     %rax
    cmp     %rdi, %rax
    jae     .Lstage2

    mov     %r9, %r10               # mask = n/2
.Lbr_carry:
    test    %r10, %r8
    jz      .Lbr_set
    xor     %r10, %r8               # clear bit, carry to next lower
    shr     $1,   %r10
    jmp     .Lbr_carry
.Lbr_set:
    or      %r10, %r8
    jmp     .Lbr_loop

# ============================================================
#  Stage len = 2.  tw[0] = 1 + 0i  ->  plain add / subtract.
# ============================================================
    .p2align 4
.Lstage2:
    mov     %rcx, %r10              # p   = y
    mov     %rdi, %r11
    shl     $4,   %r11
    add     %rcx, %r11              # end = y + 16*n

    .p2align 4
.Ls2_loop:
    movupd  (%r10),   %xmm0         # a
    movupd  16(%r10), %xmm1         # b
    movapd  %xmm0, %xmm2
    addpd   %xmm1, %xmm0            # a + b
    subpd   %xmm1, %xmm2            # a - b
    movupd  %xmm0, (%r10)
    movupd  %xmm2, 16(%r10)
    add     $32, %r10
    cmp     %r11, %r10
    jb      .Ls2_loop

    cmp     $2, %rdi
    je      .Ldone

# ============================================================
#  Stages len = 4, 8, ..., n
#    rbx = len, rbp = half, r12 = 16*step (twiddle byte stride)
#    r13 = n,   r14 = y,    r15 = tw
# ============================================================
    mov     %rdi, %r13
    mov     %rcx, %r14
    mov     %rsi, %r15
    mov     $4,   %rbx              # len = 4

    .p2align 4
.Lstage_loop:
    mov     %rbx, %rbp
    shr     $1,   %rbp              # half = len/2

    mov     %r13, %rax              # n
    xor     %rdx, %rdx
    div     %rbx                    # rax = n / len = step
    mov     %rax, %r12
    shl     $4,   %r12              # twiddle stride in bytes

    xor     %r8,  %r8               # s = 0

    .p2align 4
.Lblock_loop:
    mov     %r8,  %rax
    shl     $4,   %rax
    lea     (%r14,%rax), %r9        # a_ptr = y + 16*s
    mov     %rbp, %rax
    shl     $4,   %rax
    lea     (%r9,%rax),  %r10       # b_ptr = a_ptr + 16*half

    xor     %r11, %r11              # twiddle byte offset
    mov     %rbp, %rcx
    shr     $1,   %rcx              # half/2 vector iterations

    .p2align 4
.Lj_loop:
    # --- two twiddles, strided by r12 bytes ---
    vmovupd (%r15,%r11), %xmm2              # [wr0 wi0]
    add     %r12, %r11
    vmovupd (%r15,%r11), %xmm3              # [wr1 wi1]
    add     %r12, %r11
    vinsertf128 $1, %xmm3, %ymm2, %ymm2     # [wr0 wi0 wr1 wi1]

    vmovddup  %ymm2, %ymm4                  # [wr0 wr0 wr1 wr1]
    vpermilpd $0x0F, %ymm2, %ymm5           # [wi0 wi0 wi1 wi1]

    vmovupd (%r9),  %ymm0                   # a = [ar0 ai0 ar1 ai1]
    vmovupd (%r10), %ymm1                   # b = [br0 bi0 br1 bi1]

    vpermilpd $0x05, %ymm1, %ymm6           # [bi0 br0 bi1 br1]
    vmulpd    %ymm1, %ymm4, %ymm7           # wr*b
    vmulpd    %ymm6, %ymm5, %ymm6           # wi*swap(b)
    vaddsubpd %ymm6, %ymm7, %ymm7           # t = [wr*br-wi*bi, wr*bi+wi*br]

    vsubpd  %ymm7, %ymm0, %ymm1             # a - t
    vaddpd  %ymm7, %ymm0, %ymm0             # a + t
    vmovupd %ymm0, (%r9)
    vmovupd %ymm1, (%r10)

    add     $32, %r9
    add     $32, %r10
    dec     %rcx
    jnz     .Lj_loop

    add     %rbx, %r8               # s += len
    cmp     %r13, %r8
    jb      .Lblock_loop

    shl     $1, %rbx                # len *= 2
    cmp     %r13, %rbx
    jbe     .Lstage_loop

    vzeroupper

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
