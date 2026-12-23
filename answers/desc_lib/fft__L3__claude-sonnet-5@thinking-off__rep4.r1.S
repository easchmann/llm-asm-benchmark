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
    sub     $8, %rsp            # keep 16-byte alignment (6 pushes + this = even)

    mov     %rdi, %rbx          # n
    mov     %rsi, %r12          # tw
    mov     %rdx, %r13          # x
    mov     %rcx, %r14          # y

    mov     %rbx, %r15
    sar     $1, %r15            # h = n/2

    mov     %r15, %rbp
    shl     $4, %rbp            # rbp = h*16 bytes (size of one half buffer)

    # Allocate space for evens buffer, odds buffer, and subtw buffer (all callee-saved via offsets from rsp, pointers kept on stack)
    mov     %rbp, %rax
    shl     $1, %rax            # evens+odds total bytes
    mov     %r15, %rcx
    sar     $1, %rcx            # h/2
    mov     %rcx, %r9           # save subcount for later use (will store to stack)
    shl     $4, %rcx            # subtw bytes = (h/2)*16
    add     %rcx, %rax
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp

    # layout: [rsp .. rsp+rbp) = evens, [rsp+rbp .. rsp+2*rbp) = odds,
    # [rsp+2*rbp .. rsp+2*rbp+subtwbytes) = subtw
    mov     %rsp, %r8           # evens buffer pointer - need to preserve across calls
    # We'll store these pointers on the stack itself isn't safe (we allocate below them).
    # Instead store pointers below our allocation in the stack area we reserved before (use extra slots).

    # Reserve additional 32 bytes above for 2 saved pointers (evens, odds) and 1 for subtw ptr and count
    # Simplify: push them as needed using additional stack slots allocated now.
    sub     $32, %rsp
    # new area at rsp: [0]=evens ptr,[8]=odds ptr,[16]=subtw ptr,[24]=subcount
    mov     %r8, %rax            # evens buffer pointer currently = old rsp (before this sub) which is now rsp+32
    add     $32, %rax
    mov     %rax, 0(%rsp)        # evens ptr
    lea     (%rax, %rbp), %rdx
    mov     %rdx, 8(%rsp)        # odds ptr
    mov     %r9, 24(%rsp)        # subcount (h/2)
    mov     %rbp, %rcx
    shl     $1, %rcx
    lea     (%rax, %rcx), %rdx   # subtw ptr = evens_base + 2*rbp
    mov     %rdx, 16(%rsp)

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
    mov     0(%rsp), %r8
    movupd  %xmm0, (%r8, %rax)
    mov     8(%rsp), %r9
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
    mov     16(%rsp), %rsi       # subtw (may be garbage pointer if subcount==0, but unused by base case)
    mov     0(%rsp), %rdx        # evens
    mov     %r14, %rcx
    call    fft

    mov     %r15, %rdi
    mov     16(%rsp), %rsi
    mov     8(%rsp), %rdx        # odds
    lea     (%r14, %rbp), %rcx
    call    fft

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

    # restore stack: undo the two sub operations
    mov     %rbp, %rax
    shl     $1, %rax            # evens+odds total bytes
    mov     %r15, %rcx
    sar     $1, %rcx            # h/2
    shl     $4, %rcx            # subtw bytes
    add     %rcx, %rax
    add     $15, %rax
    and     $-16, %rax
    add     $32, %rax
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
