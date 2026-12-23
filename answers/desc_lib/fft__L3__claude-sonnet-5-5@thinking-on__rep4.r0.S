    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi=n, rsi=tw, rdx=x, rcx=y
fft:
    push    %rbx
    push    %r12
    push    %r13

    bsf     %rdi, %r8            # log2(n)
    xor     %r9d, %r9d           # j
.Lcp:
    cmp     %rdi, %r9
    jae     .Lcpend
    mov     %r9, %r10
    xor     %eax, %eax
    mov     %r8, %r11
    test    %r11, %r11
    jz      .Lskip
.Lrev:
    shr     $1, %r10
    adc     %rax, %rax
    dec     %r11
    jnz     .Lrev
.Lskip:
    shl     $4, %rax
    mov     %r9, %rbx
    shl     $4, %rbx
    movups  (%rdx,%rbx), %xmm0
    movups  %xmm0, (%rcx,%rax)
    inc     %r9
    jmp     .Lcp
.Lcpend:
    mov     $1, %r8              # half (complex elements)
    mov     %rdi, %r9
    shr     $1, %r9              # twiddle stride
    mov     %rdi, %r13
    shl     $4, %r13
    add     %rcx, %r13           # end pointer of y
.Lstage:
    cmp     %rdi, %r8
    jae     .Ldone
    mov     %r8, %rbx
    shl     $4, %rbx             # half in bytes
    mov     %r9, %rdx
    shl     $4, %rdx             # twiddle step in bytes
    mov     %rcx, %r10
.Lbase:
    cmp     %r13, %r10
    jae     .Lstageend
    xor     %r11d, %r11d
    xor     %r12d, %r12d
.Lk:
    vmovupd (%rsi,%r12), %xmm1
    vmovddup %xmm1, %xmm2
    vunpckhpd %xmm1, %xmm1, %xmm3
    lea     (%r10,%r11), %rax
    vmovupd (%rax), %xmm0
    vmovupd (%rax,%rbx), %xmm4
    vmulpd  %xmm2, %xmm4, %xmm5
    vpermilpd $1, %xmm4, %xmm6
    vmulpd  %xmm3, %xmm6, %xmm6
    vaddsubpd %xmm6, %xmm5, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm7
    vsubpd  %xmm5, %xmm0, %xmm8
    vmovupd %xmm7, (%rax)
    vmovupd %xmm8, (%rax,%rbx)
    add     %rdx, %r12
    add     $16, %r11
    cmp     %rbx, %r11
    jb      .Lk
    lea     (%r10,%rbx,2), %r10
    jmp     .Lbase
.Lstageend:
    shl     $1, %r8
    shr     $1, %r9
    jmp     .Lstage
.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
