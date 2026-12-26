.section .text
.globl trmv
.type trmv, @function
.align 16
trmv:
.cfi_startproc
    # rdi = n, rsi = L, rdx = x, rcx = y
    mov     %rdi, %r9            # r9 = n
    test    %r9, %r9
    jle     .Lend                # n >= 1 per spec

    lea     (,%r9,8), %r10       # r10 = row_stride = n*8 bytes
    mov     %rsi, %r11           # r11 = row_ptr = L
    xor     %r8, %r8             # i = 0

.Louter:
    vxorpd  %ymm0, %ymm0, %ymm0  # vector accumulator = 0
    vxorpd  %xmm3, %xmm3, %xmm3  # scalar remainder accumulator = 0
    xor     %rax, %rax           # j = 0

    cmp     $3, %r8
    jl      .Lscalar_loop        # if i < 3, skip vector loop

    # vector loop limit = i - 3
    mov     %r8, %rdi
    sub     $3, %rdi             # rdi = i - 3

.Lvec_loop:
    cmp     %rax, %rdi
    jg      .Lscalar_loop        # exit if j > i-3

    vmovupd (%r11,%rax,8), %ymm1   # load 4 doubles from L row
    vmovupd (%rdx,%rax,8), %ymm2   # load 4 doubles from x
    vmulpd  %ymm2, %ymm1, %ymm1    # multiply
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    add     $4, %rax               # j += 4
    jmp     .Lvec_loop

.Lscalar_loop:
    cmp     %rax, %r8
    jg      .Lstore                # exit if j > i

    movsd   (%r11,%rax,8), %xmm1   # load L element
    movsd   (%rdx,%rax,8), %xmm2   # load x element
    mulsd   %xmm2, %xmm1           # multiply
    vaddsd  %xmm1, %xmm3, %xmm3    # accumulate scalar remainder
    inc     %rax
    jmp     .Lscalar_loop

.Lstore:
    # Horizontal sum of ymm0 (4 doubles) using two vhaddpd
    vhaddpd %ymm0, %ymm0, %ymm0    # ymm0[0]=a0+a1, ymm0[1]=a2+a3, upper lanes duplicated
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0[0] = total sum of 4 elements
    vaddsd  %xmm3, %xmm0, %xmm0    # add scalar remainder
    vmovsd  %xmm0, (%rcx,%r8,8)    # store y[i]

    # Next row
    inc     %r8
    add     %r10, %r11             # row_ptr += row_stride
    cmp     %r8, %r9
    jl      .Louter

.Lend:
    vzeroupper
    ret
.cfi_endproc
.size trmv, .-trmv
