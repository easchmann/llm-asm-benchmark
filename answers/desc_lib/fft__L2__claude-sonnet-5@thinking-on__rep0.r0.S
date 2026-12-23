    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y   (SysV ABI)
#
# Internal recursive worker "fft_rec" extends the calling convention with
# two extra arguments that are never visible to external callers:
#   r8 = tablestep  (index multiplier into the full top-level tw array)
#   r9 = stride     (byte stride between consecutive complex elements of x
#                     that belong to this sub-problem)
#
# The exported entry point just seeds these two extra values and tail-jumps
# into the recursive body, so externally this is still a single function.

fft:
    mov     $1, %r8        # tablestep = 1 at the top level
    mov     $16, %r9       # stride = 16 bytes (1 complex element)
    jmp     fft_rec

fft_rec:
    cmp     $1, %rdi
    jne     .Lrecurse

    # base case: single complex element, just copy it
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    ret

.Lrecurse:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $8, %rsp        # keep 16-byte stack alignment at call sites

    mov     %rsi, %rbx       # tw   (constant base pointer throughout)
    mov     %rdx, %r12       # x
    mov     %rcx, %r13       # y
    mov     %r8,  %r14       # tablestep (current level)
    mov     %r9,  %r15       # stride    (current level)
    mov     %rdi, %rbp
    shr     $1, %rbp         # half = n / 2

    # ---- first recursive call: even-indexed elements -> y[0 .. half-1] ----
    mov     %rbp, %rdi
    mov     %rbx, %rsi
    mov     %r12, %rdx
    mov     %r13, %rcx
    mov     %r14, %r8
    add     %r14, %r8        # tablestep * 2
    mov     %r15, %r9
    add     %r15, %r9        # stride * 2
    call    fft_rec

    # ---- second recursive call: odd-indexed elements -> y[half .. n-1] ----
    mov     %rbp, %rdi
    mov     %rbx, %rsi
    lea     (%r12,%r15), %rdx       # x + stride
    mov     %rbp, %rax
    shl     $4, %rax                # half * 16
    lea     (%r13,%rax), %rcx       # y + half*16
    mov     %r14, %r8
    add     %r14, %r8               # tablestep * 2
    mov     %r15, %r9
    add     %r15, %r9               # stride * 2
    call    fft_rec

    # ---- combine: y[k] = E_k + tw[k*tablestep]*O_k
    #               y[half+k] = E_k - tw[k*tablestep]*O_k ----
    mov     %r14, %r9
    shl     $4, %r9                 # step (bytes) between successive tw entries
    mov     %rbp, %rax
    shl     $4, %rax                # half_offset = half * 16
    mov     %rbx, %r10              # tw moving pointer
    mov     %r13, %r11              # E (y) moving pointer
    lea     (%r13,%rax), %r8        # O (y) moving pointer
    mov     %rbp, %rcx              # loop counter = half

.Lcombine:
    test    %rcx, %rcx
    jz      .Ldone

    movsd   (%r10), %xmm0           # twr
    movsd   8(%r10), %xmm1          # twi
    movsd   (%r8), %xmm2            # or
    movsd   8(%r8), %xmm3           # oi

    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4            # twr*or
    movapd  %xmm1, %xmm5
    mulsd   %xmm3, %xmm5            # twi*oi
    subsd   %xmm5, %xmm4            # tr = twr*or - twi*oi

    mulsd   %xmm3, %xmm0            # twr*oi
    mulsd   %xmm2, %xmm1            # twi*or
    addsd   %xmm1, %xmm0            # ti = twr*oi + twi*or

    movsd   (%r11), %xmm2           # er
    movsd   8(%r11), %xmm3          # ei

    movapd  %xmm2, %xmm6
    addsd   %xmm4, %xmm6            # er + tr
    movapd  %xmm3, %xmm7
    addsd   %xmm0, %xmm7            # ei + ti
    movsd   %xmm6, (%r11)
    movsd   %xmm7, 8(%r11)

    subsd   %xmm4, %xmm2            # er - tr
    subsd   %xmm0, %xmm3            # ei - ti
    movsd   %xmm2, (%r8)
    movsd   %xmm3, 8(%r8)

    add     %r9, %r10
    add     $16, %r11
    add     $16, %r8
    dec     %rcx
    jmp     .Lcombine

.Ldone:
    add     $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size fft, .-fft

    .section .note.GNU-stack,"",@progbits
