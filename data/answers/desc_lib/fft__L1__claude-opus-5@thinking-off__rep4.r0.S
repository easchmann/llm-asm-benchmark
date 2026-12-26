    .text
    .globl  fft
    .type   fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n   rsi = tw   rdx = x   rcx = y
#
# Iterative radix-2 decimation-in-time Cooley-Tukey FFT.
#
#   step 1:  y[bitrev(j)] = x[j]
#   step 2:  for len = 2,4,8,...,n:
#              half = len/2 ;  stp = n/len
#              for i = 0, len, 2*len, ...:
#                for j = 0 .. half-1:
#                  w = tw[j*stp]
#                  u = y[i+j] ;  t = w * y[i+j+half]
#                  y[i+j] = u + t ;  y[i+j+half] = u - t
#
# Only the first half of the twiddle table is ever addressed, since
# j*stp <= (half-1)*stp < n/2; the sign-flipped upper half of w() is
# therefore never needed.

fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12                  # n
    mov     %rsi, %r13                  # tw
    mov     %rdx, %r14                  # x
    mov     %rcx, %r15                  # y

    cmp     $1, %r12
    jne     .Lbig

    # ---------------- n == 1 : y[0] = x[0] ----------------
    movupd  (%r14), %xmm0
    movupd  %xmm0, (%r15)
    jmp     .Ldone

# ---------------------------------------------------------------
# step 1 : bit-reversal copy   y[bitrev(j)] = x[j]
# ---------------------------------------------------------------
.Lbig:
    bsr     %r12, %rbp                  # rbp = log2(n), >= 1
    mov     $64, %r9
    sub     %rbp, %r9                   # r9 = 64 - log2(n)

    mov     $0x5555555555555555, %r10
    mov     $0x3333333333333333, %r11
    mov     $0x0f0f0f0f0f0f0f0f, %rbx

    xor     %r8, %r8                    # j = 0
.Lbrloop:
    mov     %r8, %rax
    mov     %rax, %rdx                  # swap neighbouring bits
    shr     $1, %rdx
    and     %r10, %rdx
    and     %r10, %rax
    add     %rax, %rax
    or      %rdx, %rax
    mov     %rax, %rdx                  # swap bit pairs
    shr     $2, %rdx
    and     %r11, %rdx
    and     %r11, %rax
    shl     $2, %rax
    or      %rdx, %rax
    mov     %rax, %rdx                  # swap nibbles
    shr     $4, %rdx
    and     %rbx, %rdx
    and     %rbx, %rax
    shl     $4, %rax
    or      %rdx, %rax
    bswap   %rax                        # swap bytes -> full bit reversal
    mov     %r9, %rcx
    shr     %cl, %rax                   # rax = bitrev_{log2 n}(j)

    add     %rax, %rax                  # 2*bitrev(j)
    mov     %r8, %rdx
    add     %rdx, %rdx                  # 2*j
    movupd  (%r14,%rdx,8), %xmm0        # x[j]
    movupd  %xmm0, (%r15,%rax,8)        # -> y[bitrev(j)]

    inc     %r8
    cmp     %r12, %r8
    jb      .Lbrloop

    # r14 (x) is no longer needed; reuse it freely below.
    mov     %r12, %r14
    shl     $4, %r14                    # r14 = 16*n = byte size of y

# ---------------------------------------------------------------
# step 2a : first stage, len = 2, half = 1, w = tw[0]
# ---------------------------------------------------------------
    movupd  (%r13), %xmm7               # (wr, wi)
    movapd  %xmm7, %xmm6
    unpcklpd %xmm6, %xmm6               # (wr, wr)
    unpckhpd %xmm7, %xmm7               # (wi, wi)

    mov     %r15, %rax                  # p = y
    lea     (%r15,%r14), %rdi           # end = y + 16*n
.Lstage2:
    movupd  (%rax), %xmm0               # u = (ur, ui)
    movupd  16(%rax), %xmm1             # v = (vr, vi)
    movapd  %xmm1, %xmm2
    shufpd  $1, %xmm2, %xmm2            # (vi, vr)
    mulpd   %xmm6, %xmm1               # (wr*vr, wr*vi)
    mulpd   %xmm7, %xmm2               # (wi*vi, wi*vr)
    addsubpd %xmm2, %xmm1              # t = (wr*vr - wi*vi, wr*vi + wi*vr)
    movapd  %xmm0, %xmm3
    addpd   %xmm1, %xmm0               # u + t
    subpd   %xmm1, %xmm3               # u - t
    movupd  %xmm0, (%rax)
    movupd  %xmm3, 16(%rax)
    add     $32, %rax
    cmp     %rdi, %rax
    jb      .Lstage2

    cmp     $2, %r12
    je      .Lfinish

# ---------------------------------------------------------------
# step 2b : remaining stages, len = 4 .. n   (half >= 2)
#   rbx = len (bytes: 16*len)    r8 = half (complex)
#   r9  = 16*stp (twiddle byte stride per j)
# ---------------------------------------------------------------
    mov     $2, %r8                     # half = 2
    mov     %r12, %r9
    shr     $2, %r9                     # stp = n/4
    shl     $4, %r9                     # r9 = 16*stp

.Lstageloop:
    mov     %r8, %rbx
    shl     $5, %rbx                    # rbx = 16*len = 32*half
    mov     %r8, %r10
    shl     $4, %r10                    # r10 = 16*half (byte gap lo->hi)
    lea     (%r9,%r9), %r11             # r11 = 32*stp (twiddle step per 2 j)

    xor     %rsi, %rsi                  # i_bytes = 0
.Lblockloop:
    lea     (%r15,%rsi), %rax           # p = y + i_bytes
    lea     (%rax,%r10), %rdx           # q = p + 16*half
    lea     (%rax,%r10), %rdi           # inner end for p
    mov     %r13, %rcx                  # tp = tw

.Linnerloop:
    vmovupd (%rcx), %xmm4               # w for j
    vinsertf128 $1, (%rcx,%r9), %ymm4, %ymm4   # w for j+1
    vunpcklpd %ymm4, %ymm4, %ymm5       # (wr,wr | wr,wr)
    vunpckhpd %ymm4, %ymm4, %ymm6       # (wi,wi | wi,wi)

    vmovupd (%rdx), %ymm1               # v (two complexes)
    vshufpd $0x5, %ymm1, %ymm1, %ymm2   # (vi,vr | vi,vr)
    vmulpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm6, %ymm2, %ymm2
    vaddsubpd %ymm2, %ymm1, %ymm1       # t = w*v

    vmovupd (%rax), %ymm0               # u
    vaddpd  %ymm1, %ymm0, %ymm3         # u + t
    vsubpd  %ymm1, %ymm0, %ymm0         # u - t
    vmovupd %ymm3, (%rax)
    vmovupd %ymm0, (%rdx)

    add     $32, %rax
    add     $32, %rdx
    add     %r11, %rcx
    cmp     %rdi, %rax
    jb      .Linnerloop

    add     %rbx, %rsi
    cmp     %r14, %rsi
    jb      .Lblockloop

    shl     $1, %r8                     # half *= 2
    shr     $1, %r9                     # stp /= 2
    cmp     %r12, %r8
    jb      .Lstageloop

.Lfinish:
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
