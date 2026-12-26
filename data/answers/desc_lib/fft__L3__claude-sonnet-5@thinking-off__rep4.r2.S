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

    mov     %rdi, %rbx          # n
    mov     %rsi, %r12          # tw
    mov     %rdx, %r13          # x
    mov     %rcx, %r14          # y

    mov     %rbx, %r15
    sar     $1, %r15            # h = n/2

    mov     %r15, %rbp
    shl     $4, %rbp            # rbp = h*16 bytes (size of one half buffer)

    # Compute total bytes needed:
    #   evens: rbp bytes
    #   odds:  rbp bytes
    #   subtw: (h/2)*16 bytes
    #   plus 32 bytes for 4 saved pointer/value slots
    mov     %r15, %r9
    sar     $1, %r9             # h/2
    mov     %r9, %rax
    shl     $4, %rax            # subtw bytes = (h/2)*16

    mov     %rbp, %rcx
    shl     $1, %rcx            # evens+odds = 2*rbp
    add     %rcx, %rax          # + subtw bytes
    add     $32, %rax           # + 4 slots for pointers/count
    add     $15, %rax
    and     $-16, %rax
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
    mov     %r9, 24(%rsp)        # subcount = h/2

    # Split x into evens/odds
    mov     0(%rsp), %r8         # evens
    mov     8(%rsp), %r9         # odds

    xor     %rcx, %rcx
    test    %r15, %r15
    jz      .Lcopy_done
.Lcopy_loop:
    mov     %rcx, %rax
    shl     $5, %rax            # j*32
    movupd  (%r13, %rax), %xmm0
    movupd  16(%r13, %rax), %xmm1

    mov     %rcx, %rax
    shl     $4, %rax            # j*16
    movupd  %xmm0, (%r8, %rax)
    movupd  %xmm1, (%r9, %rax)

    inc     %rcx
    cmp     %r15, %rcx
    jne     .Lcopy_loop
.Lcopy_done:

    mov     24(%rsp), %r10       # subcount = h/2
    test    %r10, %r10
    jz      .Lsubtw_ready

    mov     16(%rsp), %r11       # subtw buffer
    xor     %rcx, %rcx
.Lsubtw_loop:
    mov     %rcx, %rax
    shl     $5, %rax            # (2j)*16
    movupd  (%r12, %rax), %xmm0
    mov     %rcx, %rdx
    shl     $4, %rdx
    movupd  %xmm0, (%r11, %rdx)
    inc     %rcx
    cmp     %r10, %rcx
    jne     .Lsubtw_loop

.Lsubtw_ready:
    mov     %r15, %rdi
    mov     16(%rsp), %rsi       # subtw
    mov     0(%rsp), %rdx        # evens
    mov     %r14, %rcx
    call    fft

    mov     %r15, %rdi
    mov     16(%rsp), %rsi
    mov     8(%rsp), %rdx        # odds
    lea     (%r14, %rbp), %rcx
    call    fft

    mov     %r14, %r8
    lea     (%r14, %rbp), %r9

    xor     %rcx, %rcx
    test    %r15, %r15
    jz      .Lcombine_done
.Lcombine_loop:
    mov     %rcx, %rax
    shl     $4, %rax

    movupd  (%r8, %rax), %xmm1      # E[k]
    movupd  (%r9, %rax), %xmm2      # O[k]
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
    movupd  %xmm6, (%r9, %rax)

    inc     %rcx
    cmp     %r15, %rcx
    jne     .Lcombine_loop
.Lcombine_done:

    mov     %rbp, %rsp           # placeholder to avoid unused warnings (noop-safe); corrected below

    # Properly restore stack pointer to just above the 6 pushes + 8 alignment pad.
    # We saved nothing else about the original rsp, so recompute by reversing
    # the same allocation amount.
    mov     %r15, %r9
    sar     $1, %r9
    mov     %r9, %rax
    shl     $4, %rax
    mov     %rbp, %rcx
    shl     $1, %rcx
    add     %rcx, %rax
    add     $32, %rax
    add     $15, %rax
    and     $-16, %rax
    add     %rax, %rsp

    add     $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size fft, .-fft
