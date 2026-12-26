    .text
    .globl fft
    .type fft, @function
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    bsfq    %rdi, %r8               # r8 = log2(n)
    xorl    %eax, %eax              # i = 0
.Lbr_loop:
    cmpq    %rdi, %rax
    jge     .Lbr_done
    movq    %rax, %r10
    xorl    %r9d, %r9d
    movq    %r8, %r11
    testq   %r11, %r11
    jz      .Lbr_copy
.Lbr_inner:
    shrq    $1, %r10
    adcq    %r9, %r9
    decq    %r11
    jnz     .Lbr_inner
.Lbr_copy:
    movq    %rax, %r10
    shlq    $4, %r10
    vmovupd (%rdx,%r10), %xmm0
    shlq    $4, %r9
    vmovupd %xmm0, (%rcx,%r9)
    incq    %rax
    jmp     .Lbr_loop
.Lbr_done:
    movl    $2, %r8d                # len = 2
    movq    %rdi, %r10
    shlq    $3, %r10                # twiddle step in bytes = n*16/len
.Lstage:
    cmpq    %rdi, %r8
    jg      .Lend
    movq    %r8, %r9
    shlq    $3, %r9                 # half*16 bytes = len*8
    movq    %rcx, %rdx              # block pointer
.Lblock:
    movq    %r9, %rax               # remaining bytes in half
    xorl    %r11d, %r11d            # twiddle byte offset
.Lbfly:
    vmovupd (%rdx,%r9), %xmm1
    vmovupd (%rsi,%r11), %xmm2
    vmovddup %xmm2, %xmm3
    vunpckhpd %xmm2, %xmm2, %xmm2
    vmulpd  %xmm3, %xmm1, %xmm3
    vpermilpd $1, %xmm1, %xmm1
    vmulpd  %xmm2, %xmm1, %xmm1
    vaddsubpd %xmm1, %xmm3, %xmm3
    vmovupd (%rdx), %xmm0
    vaddpd  %xmm3, %xmm0, %xmm4
    vsubpd  %xmm3, %xmm0, %xmm5
    vmovupd %xmm4, (%rdx)
    vmovupd %xmm5, (%rdx,%r9)
    addq    $16, %rdx
    addq    %r10, %r11
    subq    $16, %rax
    jnz     .Lbfly
    addq    %r9, %rdx               # next block start
    movq    %rdi, %rax
    shlq    $4, %rax
    addq    %rcx, %rax              # end of y
    cmpq    %rax, %rdx
    jb      .Lblock
    shlq    $1, %r8
    shrq    $1, %r10
    jmp     .Lstage
.Lend:
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
