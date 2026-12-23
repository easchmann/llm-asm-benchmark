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

    mov     %rdi, %rbx          # n
    mov     %rsi, %r12          # tw
    mov     %rdx, %r13          # x
    mov     %rcx, %r14          # y

    mov     %rbx, %r15
    sar     $1, %r15            # h = n/2

    mov     %r15, %rbp
    shl     $4, %rbp            # rbp = h*16 bytes (size of one half buffer)

    mov     %rbp, %rax
    shl     $1, %rax            # total bytes for evens+odds buffers
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, %r8           # evens buffer
    lea     (%rsp, %rbp), %r9   # odds buffer

    xor     %rcx, %rcx
    test    %r15, %r15
    jz      .Lcopy_done
.Lcopy_loop:
    mov     %rcx, %rax
    shl     $5, %rax            # j*32
    movupd  (%r13, %rax), %xmm0
    movupd  16(%r13, %rax), %xmm1

    mov     %rcx, %rdx
    shl     $4, %rdx            # j*16
    movupd  %xmm0, (%r8, %rdx)
    movupd  %xmm1, (%r9, %rdx)

    inc     %rcx
    cmp     %r15, %rcx
    jne     .Lcopy_loop
.Lcopy_done:

    mov     %r15, %r10
    sar     $1, %r10            # h/2, number of twiddles needed by sub-call
    xor     %r11, %r11
    test    %r10, %r10
    jz      .Lsubtw_ready

    mov     %r10, %rax
    shl     $4, %rax
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, %r11          # subtw buffer

    xor     %rcx, %rcx
.Lsubtw_loop:
    mov     %rcx, %rdx
    shl     $5, %rdx            # (2j)*16
    movupd  (%r12, %rdx), %xmm0
    mov     %rcx, %rsi
    shl     $4, %rsi
    movupd  %xmm0, (%r11, %rsi)
    inc     %rcx
    cmp     %r10, %rcx
    jne     .Lsubtw_loop

.Lsubtw_ready:
    mov     %r15, %rdi
    mov     %r11, %rsi
    mov     %r8, %rdx
    mov     %r14, %rcx
    call    fft

    mov     %r15, %rdi
    mov     %r11, %rsi
    mov     %r9, %rdx
    lea     (%r14, %rbp), %rcx
    call    fft

    test    %r11, %r11
    jz      .Lfree_subtw_done
    mov     %r10, %rax
    shl     $4, %rax
    add     $15, %rax
    and     $-16, %rax
    add     %rax, %rsp
.Lfree_subtw_done:

    lea     (%r14, %rbp), %r9
    mov     %r14, %r8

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

    mov     %rbp, %rax
    shl     $1, %rax
    add     $15, %rax
    and     $-16, %rax
    add     %rax, %rsp

    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size fft, .-fft
