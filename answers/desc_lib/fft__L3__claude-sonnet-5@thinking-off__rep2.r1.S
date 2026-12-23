.text
.globl fft
.type fft, @function

#############################################################################
# fft_rec(n, tw, stride, x, y)
#   rdi = n       : number of complex points (power of two, >= 1)
#   rsi = tw      : pointer to twiddle table base (array of complex doubles)
#   rdx = stride  : tw[stride*m] holds e^(-2*pi*i*m/n), for m = 0..n/2-1
#   rcx = x       : input pointer, n complex numbers interleaved (re,im)
#   r8  = y       : output pointer, n complex numbers interleaved (re,im)
#
# y[k] = sum_{j=0}^{n-1} x[j] * e^(-2*pi*i*j*k/n), via radix-2 DIT recursion.
#############################################################################
.type fft_rec, @function
fft_rec:
    cmpq  $1, %rdi
    jne   .Lrec_general

    movq  (%rcx), %rax
    movq  %rax, (%r8)
    movq  8(%rcx), %rax
    movq  %rax, 8(%r8)
    ret

.Lrec_general:
    push  %rbp
    mov   %rsp, %rbp
    push  %rbx
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    push  %r15            # padding to keep 16-byte alignment (6 pushes total after rbp's push => 7 incl rbp, odd; +1 padding = 8, even => 16-aligned since original rsp at entry was 16-aligned minus 8 for return addr)

    # Reserve fixed area for saved args/vars (10 slots * 8 bytes = 80 bytes)
    sub   $80, %rsp
    # -8(%rbp): n       -16(%rbp): tw      -24(%rbp): stride
    # -32(%rbp): x      -40(%rbp): y       -48(%rbp): half (=n/2)
    # -56(%rbp): Ex     -64(%rbp): Ox      -72(%rbp): Ey    -80(%rbp): Oy

    mov   %rdi, -8(%rbp)
    mov   %rsi, -16(%rbp)
    mov   %rdx, -24(%rbp)
    mov   %rcx, -32(%rbp)
    mov   %r8,  -40(%rbp)

    mov   %rdi, %rax
    shr   $1, %rax
    mov   %rax, -48(%rbp)

    # Allocate 4 sub-arrays of half*16 bytes each = n*32 bytes total.
    mov   %rdi, %rax
    shl   $5, %rax          # n*32 bytes needed
    add   $15, %rax
    and   $-16, %rax        # round up to multiple of 16
    sub   %rax, %rsp
    # %rsp remains 16-byte aligned here since it started aligned
    # and we subtract a multiple of 16.

    mov   %rsp, %r9
    mov   -48(%rbp), %rax
    shl   $4, %rax
    mov   %r9,  -56(%rbp)          # Ex base
    lea   (%r9,%rax), %r10
    mov   %r10, -64(%rbp)          # Ox base
    lea   (%r10,%rax), %r11
    mov   %r11, -72(%rbp)          # Ey base
    lea   (%r11,%rax), %r12
    mov   %r12, -80(%rbp)          # Oy base

    # Split x into even-indexed (Ex) and odd-indexed (Ox) halves.
    mov   -32(%rbp), %rcx
    mov   -56(%rbp), %r13          # Ex write ptr
    mov   -64(%rbp), %r14          # Ox write ptr
    mov   -48(%rbp), %r15          # loop count = half
    xor   %rbx, %rbx
.Lsplit_loop:
    cmp   %r15, %rbx
    jge   .Lsplit_done
    mov   %rbx, %rax
    shl   $5, %rax                 # j*32 = byte offset of x[2*j]
    lea   (%rcx,%rax), %rdx
    movupd (%rdx), %xmm0
    movupd %xmm0, (%r13)
    movupd 16(%rdx), %xmm1
    movupd %xmm1, (%r14)
    add   $16, %r13
    add   $16, %r14
    inc   %rbx
    jmp   .Lsplit_loop
.Lsplit_done:

    # Recurse on even half -> Ey, with doubled stride.
    mov   -48(%rbp), %rdi
    mov   -16(%rbp), %rsi
    mov   -24(%rbp), %rdx
    shl   $1, %rdx
    mov   -56(%rbp), %rcx
    mov   -72(%rbp), %r8
    call  fft_rec

    # Recurse on odd half -> Oy, with doubled stride.
    mov   -48(%rbp), %rdi
    mov   -16(%rbp), %rsi
    mov   -24(%rbp), %rdx
    shl   $1, %rdx
    mov   -64(%rbp), %rcx
    mov   -80(%rbp), %r8
    call  fft_rec

    # Combine:
    #   t          = tw[stride*k] * Oy[k]
    #   y[k]       = Ey[k] + t
    #   y[k+half]  = Ey[k] - t
    mov   -16(%rbp), %r9           # tw
    mov   -24(%rbp), %r10          # stride
    mov   -72(%rbp), %r11          # Ey
    mov   -80(%rbp), %r12          # Oy
    mov   -40(%rbp), %r13          # y
    mov   -48(%rbp), %r14          # half
    xor   %r15, %r15               # k
.Lcombine_loop:
    cmp   %r14, %r15
    jge   .Lcombine_done

    mov   %r10, %rax
    imul  %r15, %rax               # stride*k
    shl   $4, %rax                 # *16 bytes
    lea   (%r9,%rax), %rbx
    movsd (%rbx), %xmm0            # tw_re
    movsd 8(%rbx), %xmm1           # tw_im

    mov   %r15, %rax
    shl   $4, %rax                 # k*16
    lea   (%r12,%rax), %rbx
    movsd (%rbx), %xmm2            # oy_re
    movsd 8(%rbx), %xmm3           # oy_im

    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4             # tw_re*oy_re
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5             # tw_im*oy_im
    subsd %xmm5, %xmm4             # t_re

    movsd %xmm0, %xmm6
    mulsd %xmm3, %xmm6             # tw_re*oy_im
    movsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7             # tw_im*oy_re
    addsd %xmm7, %xmm6             # t_im

    lea   (%r11,%rax), %rbx        # &Ey[k]  (rax == k*16)
    movsd (%rbx), %xmm0            # ey_re
    movsd 8(%rbx), %xmm1           # ey_im

    movsd %xmm0, %xmm2
    addsd %xmm4, %xmm2             # re = ey_re + t_re
    movsd %xmm1, %xmm3
    addsd %xmm6, %xmm3             # im = ey_im + t_im

    lea   (%r13,%rax), %rbx        # &y[k]
    movsd %xmm2, (%rbx)
    movsd %xmm3, 8(%rbx)

    movsd %xmm0, %xmm2
    subsd %xmm4, %xmm2             # re = ey_re - t_re
    movsd %xmm1, %xmm3
    subsd %xmm6, %xmm3             # im = ey_im - t_im

    mov   %r14, %rdx
    add   %r15, %rdx               # k + half
    shl   $4, %rdx
    lea   (%r13,%rdx), %rbx        # &y[k+half]
    movsd %xmm2, (%rbx)
    movsd %xmm3, 8(%rbx)

    inc   %r15
    jmp   .Lcombine_loop
.Lcombine_done:

    # Restore saved registers: rsp currently points right below where
    # we pushed them (we never touched that region except via rbp-relative
    # fixed-frame + the dynamic suballocation which is further below).
    lea   -48(%rbp), %rsp    # rsp = location just above the 6 pushed regs' slot area start
    # Actually simplest: recompute rsp from rbp directly to the point
    # right after the 6 pushes (rbx,r12,r13,r14,r15,r15-pad), i.e. 48 bytes
    # below the pushed rbp value, which is exactly %rbp - 48.
    pop   %r15   # discard padding
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbx
    pop   %rbp
    ret

#############################################################################
# fft(n, tw, x, y): public entry point.
#   rdi = n, rsi = tw, rdx = x, rcx = y   (incoming)
# fft_rec wants: rdi = n, rsi = tw, rdx = stride, rcx = x, r8 = y
#############################################################################
fft:
    mov   %rcx, %r8        # y -> r8   (do this before rcx is reused)
    mov   %rdx, %rcx        # x -> rcx
    mov   $1, %rdx           # stride = 1
    jmp   fft_rec
