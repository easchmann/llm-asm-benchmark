.text
.globl fft
.type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    cmp     $1, %rdi
    jne     .Lrecurse

    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%rcx)
    ret

.Lrecurse:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    # 6 pushes -> rsp % 16 == 0 still (was 16-aligned at entry before the call
    # pushed return addr, so at function entry rsp%16==8; after 6 pushes rsp%16==8)
    sub     $8, %rsp            # now rsp % 16 == 0

    mov     %rsp, %rbx          # save base rsp (after pushes+pad) for later restore

    mov     %rdi, %r13          # n  (temporarily; will overwrite x/n regs carefully)
    mov     %rsi, %r12          # tw
    mov     %rdx, %r14          # x   -- note: reuse r14 temporarily, will fix
    mov     %rcx, %r15          # y

    # We need: n in some reg, tw, x, y, h = n/2, rbp = h*16
    # Let's use:
    #   r13 = n
    #   r12 = tw
    #   r14 = x
    #   r15 = y
    # (already set above)

    mov     %r13, %r9
    sar     $1, %r9             # h = n/2
    mov     %r9, %rbp
    shl     $4, %rbp            # rbp = h*16 bytes (size of one half buffer)

    # subcount = h/2
    mov     %r9, %r10
    sar     $1, %r10            # h/2

    mov     %r10, %rax
    shl     $4, %rax            # subtw bytes = (h/2)*16

    mov     %rbp, %rcx
    shl     $1, %rcx            # evens+odds = 2*rbp
    add     %rcx, %rax          # + subtw bytes
    add     $32, %rax           # + 4 slots for pointers/count
    add     $15, %rax
    and     $-16, %rax
    mov     %rax, %r8           # save allocation size
    sub     %rax, %rsp          # allocate; rsp still 16-aligned since rax is multiple of 16

    # Layout from rsp upward:
    #   [rsp+0]  = evens ptr
    #   [rsp+8]  = odds ptr
    #   [rsp+16] = subtw ptr
    #   [rsp+24] = subcount (h/2)
    #   [rsp+32 ...] = evens buffer (rbp bytes), then odds buffer (rbp bytes), then subtw buffer

    lea     32(%rsp), %rax       # evens buffer base
    mov     %rax, 0(%rsp)
    lea     (%rax, %rbp), %rdx   # odds buffer base
    mov     %rdx, 8(%rsp)
    mov     %rbp, %rcx
    shl     $1, %rcx
    lea     (%rax, %rcx), %rdx   # subtw buffer base = evens_base + 2*rbp
    mov     %rdx, 16(%rsp)
    mov     %r10, 24(%rsp)        # subcount = h/2

    # h is needed repeatedly; recompute from r13
    mov     %r13, %r9
    sar     $1, %r9              # h

    # Split x into evens/odds
    mov     0(%rsp), %r11        # evens
    mov     8(%rsp), %rax        # odds  (use rax as temp holder, careful not clobbered)
    mov     %rax, %r10           # odds ptr into r10 (reuse, subcount already stored on stack)

    xor     %rcx, %rcx
    test    %r9, %r9
    jz      .Lcopy_done
.Lcopy_loop:
    mov     %rcx, %rax
    shl     $5, %rax            # j*32
    movupd  (%r14, %rax), %xmm0
    movupd  16(%r14, %rax), %xmm1

    mov     %rcx, %rax
    shl     $4, %rax            # j*16
    movupd  %xmm0, (%r11, %rax)
    movupd  %xmm1, (%r10, %rax)

    inc     %rcx
    cmp     %r9, %rcx
    jne     .Lcopy_loop
.Lcopy_done:

    mov     24(%rsp), %rax       # subcount = h/2
    test    %rax, %rax
    jz      .Lsubtw_ready

    mov     16(%rsp), %r11       # subtw buffer
    xor     %rcx, %rcx
.Lsubtw_loop:
    mov     %rcx, %rdx
    shl     $5, %rdx            # (2j)*16
    movupd  (%r12, %rdx), %xmm0
    mov     %rcx, %rdx
    shl     $4, %rdx
    movupd  %xmm0, (%r11, %rdx)
    inc     %rcx
    cmp     %rax, %rcx
    jne     .Lsubtw_loop

.Lsubtw_ready:
    mov     %r9, %rdi            # h
    mov     16(%rsp), %rsi       # subtw
    mov     0(%rsp), %rdx        # evens
    mov     %r15, %rcx           # y
    call    fft

    mov     %r9, %rdi            # h
    mov     16(%rsp), %rsi
    mov     8(%rsp), %rdx        # odds
    lea     (%r15, %rbp), %rcx
    call    fft

    mov     %r15, %r8            # E base = y
    lea     (%r15, %rbp), %r11   # O base = y + rbp (use r11, since r9 needed = h)

    xor     %rcx, %rcx
    test    %r9, %r9
    jz      .Lcombine_done
.Lcombine_loop:
    mov     %rcx, %rax
    shl     $4, %rax

    movupd  (%r8, %rax), %xmm1      # E[k]
    movupd  (%r11, %rax), %xmm2     # O[k]
    movupd  (%r12, %rax), %xmm3     # tw[k]

    movapd  %xmm3, %xmm4
    unpcklpd %xmm4, %xmm4            # (Tr, Tr)
    movapd  %xmm3, %xmm5
    unpckhpd %xmm5, %xmm5            # (Ti, Ti)

    movapd  %xmm2, %xmm6             # (Or, Oi)
    mulpd   %xmm4, %xmm6             # (Tr*Or, Tr*Oi)

    movapd  %xmm2, %xmm7
    shufpd  $1, %xmm7, %xmm7         # (Oi, Or)
    mulpd   %xmm5, %xmm7             # (Ti*Oi, Ti*Or)

    movapd  %xmm6, %xmm0
    subsd   %xmm7, %xmm0             # low: real = Tr*Or - Ti*Oi

    movapd  %xmm6, %xmm3
    unpckhpd %xmm3, %xmm3            # high of xmm6 -> low: Tr*Oi
    movapd  %xmm7, %xmm4
    unpckhpd %xmm4, %xmm4            # high of xmm7 -> low: Ti*Or
    addsd   %xmm4, %xmm3             # low: imag = Tr*Oi + Ti*Or

    unpcklpd %xmm3, %xmm0            # xmm0 = (real, imag) = T*O

    movapd  %xmm1, %xmm5
    addpd   %xmm0, %xmm5
    movupd  %xmm5, (%r8, %rax)

    movapd  %xmm1, %xmm6
    subpd   %xmm0, %xmm6
    movupd  %xmm6, (%r11, %rax)

    inc     %rcx
    cmp     %r9, %rcx
    jne     .Lcombine_loop
.Lcombine_done:

    mov     %rbx, %rsp            # restore stack pointer directly (saved before allocation)

    add     $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size fft, .-fft
