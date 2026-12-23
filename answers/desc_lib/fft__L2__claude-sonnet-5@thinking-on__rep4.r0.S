    .text
    .globl fft
    .type fft,@function
fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12      # n
    mov     %rsi, %r13      # tw
    mov     %rdx, %r14      # x
    mov     %rcx, %r15      # y

    bsf     %r12, %rbx      # L = log2(n)   (n is a power of two, n>=1)

    # ---------------------------------------------------------------
    # Bit-reversal permutation: y[rev(j)] = x[j] for j = 0 .. n-1
    # ---------------------------------------------------------------
    xor     %r8, %r8               # j = 0
bitrev_outer:
    cmp     %r12, %r8
    jge     bitrev_done

    xor     %r9, %r9                # rev = 0
    mov     %r8, %r10               # tmp = j
    mov     %rbx, %rcx              # counter = L
bitrev_inner:
    test    %rcx, %rcx
    jz      bitrev_inner_done
    shl     $1, %r9
    mov     %r10, %rax
    and     $1, %rax
    or      %rax, %r9
    shr     $1, %r10
    dec     %rcx
    jmp     bitrev_inner
bitrev_inner_done:

    mov     %r8, %rax
    shl     $4, %rax               # rax = j*16
    add     %r14, %rax             # rax = &x[j]
    mov     %r9, %rdx
    shl     $4, %rdx               # rdx = rev(j)*16
    add     %r15, %rdx             # rdx = &y[rev(j)]

    movupd  (%rax), %xmm0
    movupd  %xmm0, (%rdx)

    inc     %r8
    jmp     bitrev_outer
bitrev_done:

    cmp     $0, %rbx
    je      stage_all_done

    # ---------------------------------------------------------------
    # Iterative Cooley-Tukey butterflies, in place on y.
    # For stage s = 1 .. L: m = 1<<s, half = m/2,
    # tw index stride = n>>s (in complex elements)
    # ---------------------------------------------------------------
    mov     $1, %r8                # s = 1
stage_loop:
    cmp     %rbx, %r8
    jg      stage_all_done

    mov     %r8, %rcx
    mov     $16, %r9
    shl     %cl, %r9                # r9 = mbytes  = 16 << s
    mov     %r9, %r10
    shr     $1, %r10                # r10 = halfbytes = mbytes/2

    mov     %r12, %r11
    shr     %cl, %r11               # r11 = n >> s  (stride in complex elems)
    shl     $4, %r11                # r11 = twstepbytes

    mov     %r15, %rdi              # rdi = pb (block start pointer)
    mov     %r12, %rsi
    shl     $4, %rsi
    add     %r15, %rsi              # rsi = yend = y + n*16

block_loop:
    cmp     %rsi, %rdi
    jge     stage_next

    mov     %rdi, %rdx              # rdx = p0 = &y[k0+j]
    mov     %rdi, %rax
    add     %r10, %rax              # rax = p1 = p0 + halfbytes
    mov     %r13, %rbp              # rbp = ptw = tw

    mov     %r10, %rcx
    shr     $4, %rcx                # rcx = half_elems = halfbytes/16

inner_loop:
    test    %rcx, %rcx
    jz      inner_done

    movupd  (%rax), %xmm0           # xmm0 = A = [a, b]
    movupd  (%rbp), %xmm1           # xmm1 = C = [c, d]

    movapd  %xmm0, %xmm2
    mulpd   %xmm1, %xmm2            # xmm2 = [a*c, b*d]
    movapd  %xmm0, %xmm3
    shufpd  $1, %xmm3, %xmm3        # xmm3 = [b, a]
    mulpd   %xmm1, %xmm3            # xmm3 = [b*c, a*d]

    movapd  %xmm2, %xmm4
    shufpd  $1, %xmm4, %xmm4        # xmm4 = [b*d, a*c]
    subpd   %xmm4, %xmm2            # xmm2 = [a*c - b*d, ...]  (lane0 = real)

    movapd  %xmm3, %xmm5
    shufpd  $1, %xmm5, %xmm5        # xmm5 = [a*d, b*c]
    addpd   %xmm5, %xmm3            # xmm3 = [b*c + a*d, ...]  (lane0 = imag)

    unpcklpd %xmm3, %xmm2           # xmm2 = T = [real, imag]

    movupd  (%rdx), %xmm6           # xmm6 = U
    movapd  %xmm6, %xmm7
    addpd   %xmm2, %xmm6            # xmm6 = U + T
    subpd   %xmm2, %xmm7            # xmm7 = U - T

    movupd  %xmm6, (%rdx)
    movupd  %xmm7, (%rax)

    add     $16, %rdx
    add     $16, %rax
    add     %r11, %rbp
    dec     %rcx
    jmp     inner_loop
inner_done:

    add     %r9, %rdi
    jmp     block_loop

stage_next:
    inc     %r8
    jmp     stage_loop

stage_all_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size fft, .-fft
