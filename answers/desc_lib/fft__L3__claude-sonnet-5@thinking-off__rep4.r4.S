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
    # 6 pushes -> rsp % 16 == 8 at this point (entry rsp%16==8, each push flips)
    sub     $8, %rsp            # now rsp % 16 == 0

    mov     %rsp, %rbx          # save base rsp for later restore

    mov     %rdi, %r13          # n
    mov     %rsi, %r12          # tw
    mov     %rdx, %r14          # x
    mov     %rcx, %r15          # y

    mov     %r13, %r9
    sar     $1, %r9             # h = n/2
    mov     %r9, %rbp
    shl     $4, %rbp            # rbp = h*16 bytes (size of one half buffer)

    mov     %r9, %r10
    sar     $1, %r10            # h/2  (subcount)

    mov     %r10, %rax
    shl     $4, %rax            # subtw bytes = (h/2)*16

    mov     %rbp, %rcx
    shl     $1, %rcx            # 2*rbp (evens+odds bytes)
    add     %rcx, %rax
    add     $32, %rax           # 4 slots of 8 bytes for pointers/count
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp          # allocate; multiple of 16, keeps alignment

    # Layout:
    #   [rsp+0]  = evens ptr
    #   [rsp+8]  = odds ptr
    #   [rsp+16] = subtw ptr
    #   [rsp+24] = subcount (h/2)
    #   [rsp+32 ...] evens buffer (rbp bytes), odds buffer (rbp bytes), subtw buffer

    lea     32(%rsp), %rax       # evens buffer base
    mov     %rax, 0(%rsp)
    lea     (%rax, %rbp), %rdx   # odds buffer base
    mov     %rdx, 8(%rsp)
    mov     %rbp, %rcx
    shl     $1, %rcx
    lea     (%rax, %rcx), %rdx   # subtw buffer base = evens_base + 2*rbp
    mov     %rdx, 16(%rsp)
    mov     %r10, 24(%rsp)        # subcount = h/2

    # Split x into evens/odds
    mov     0(%rsp), %r11        # evens
    mov     8(%rsp), %r10        # odds

    xor     %rcx, %rcx
    test    %r9, %r9
    jz      .Lcopy_done
.Lcopy_loop:
    mov     %rcx, %rax
    shl     $5, %rax            # j*32 (x has stride 16 bytes per complex, 2 per iter)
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
    lea     (%r15, %rbp), %r11   # O base = y + rbp

    xor     %rcx, %rcx
    test    %r9, %r9
    jz      .Lcombine_done
.Lcombine_loop:
    mov     %rcx, %rax
    shl     $4, %rax

    movsd   (%r8, %rax), %xmm0       # Er
    movsd   8(%r8, %rax), %xmm1      # Ei
    movsd   (%r11, %rax), %xmm2      # Or
    movsd   8(%r11, %rax), %xmm3     # Oi
    movsd   (%r12, %rax), %xmm4      # Tr
    movsd   8(%r12, %rax), %xmm5     # Ti

    # product = T*O = (Tr*Or - Ti*Oi, Tr*Oi + Ti*Or)
    movapd  %xmm4, %xmm6
    mulsd   %xmm2, %xmm6             # Tr*Or
    movapd  %xmm5, %xmm7
    mulsd   %xmm3, %xmm7             # Ti*Oi
    movapd  %xmm6, %xmm8
    subsd   %xmm7, %xmm8             # real = Tr*Or - Ti*Oi

    movapd  %xmm4, %xmm6
    mulsd   %xmm3, %xmm6             # Tr*Oi
    movapd  %xmm5, %xmm7
    mulsd   %xmm2, %xmm7             # Ti*Or
    movapd  %xmm6, %xmm9
    addsd   %xmm7, %xmm9             # imag = Tr*Oi + Ti*Or

    movapd  %xmm0, %xmm10
    addsd   %xmm8, %xmm10            # y_even real = Er + real
    movapd  %xmm1, %xmm11
    addsd   %xmm9, %xmm11            # y_even imag = Ei + imag
    movsd   %xmm10, (%r8, %rax)
    movsd   %xmm11, 8(%r8, %rax)

    movapd  %xmm0, %xmm10
    subsd   %xmm8, %xmm10            # y_odd real = Er - real
    movapd  %xmm1, %xmm11
    subsd   %xmm9, %xmm11            # y_odd imag = Ei - imag
    movsd   %xmm10, (%r11, %rax)
    movsd   %xmm11, 8(%r11, %rax)

    inc     %rcx
    cmp     %r9, %rcx
    jne     .Lcombine_loop
.Lcombine_done:

    mov     %rbx, %rsp            # restore stack pointer

    add     $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size fft, .-fft
