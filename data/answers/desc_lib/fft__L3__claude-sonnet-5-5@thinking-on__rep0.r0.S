        .text
        .globl  fft
        .type   fft, @function
fft:
        push    %rbx
        # rdi=n, rsi=tw, rdx=x, rcx=y
        tzcnt   %rdi, %r8               # L = log2(n)
        xor     %r9, %r9                # i
.Lbr_loop:
        cmp     %rdi, %r9
        jge     .Lbr_done
        mov     %r9, %rax
        xor     %r10, %r10
        mov     %r8, %r11
        test    %r11, %r11
        jz      .Lbr_skip
.Lbr_inner:
        shr     $1, %rax
        adc     %r10, %r10
        dec     %r11
        jnz     .Lbr_inner
.Lbr_skip:
        shl     $4, %r10
        mov     %r9, %rax
        shl     $4, %rax
        movupd  (%rdx,%rax), %xmm0
        movupd  %xmm0, (%rcx,%r10)
        inc     %r9
        jmp     .Lbr_loop
.Lbr_done:
        mov     $1, %r8                 # half (complex count)
        mov     %rdi, %r9
        shl     $3, %r9                 # twiddle stride in bytes = (n/2)*16
.Lstage:
        cmp     %rdi, %r8
        jge     .Lfinish
        xor     %r10, %r10              # base
.Lbase_loop:
        cmp     %rdi, %r10
        jge     .Lbase_done
        mov     %r10, %rax
        shl     $4, %rax
        add     %rcx, %rax              # lower ptr
        mov     %r8, %rdx
        shl     $4, %rdx
        add     %rax, %rdx              # upper ptr
        mov     %rsi, %r11              # twiddle ptr
        xor     %ebx, %ebx
.Lk_loop:
        vmovddup (%r11), %xmm2
        vmovddup 8(%r11), %xmm3
        vmovupd (%rdx), %xmm1
        vshufpd $1, %xmm1, %xmm1, %xmm4
        vmulpd  %xmm2, %xmm1, %xmm5
        vmulpd  %xmm3, %xmm4, %xmm4
        vaddsubpd %xmm4, %xmm5, %xmm6
        vmovupd (%rax), %xmm0
        vaddpd  %xmm6, %xmm0, %xmm7
        vsubpd  %xmm6, %xmm0, %xmm8
        vmovupd %xmm7, (%rax)
        vmovupd %xmm8, (%rdx)
        add     $16, %rax
        add     $16, %rdx
        add     %r9, %r11
        inc     %rbx
        cmp     %r8, %rbx
        jl      .Lk_loop
        lea     (%r10,%r8,2), %r10
        jmp     .Lbase_loop
.Lbase_done:
        shr     $1, %r9
        shl     $1, %r8
        jmp     .Lstage
.Lfinish:
        vzeroupper
        pop     %rbx
        ret
        .size   fft, .-fft
        .section .note.GNU-stack,"",@progbits
