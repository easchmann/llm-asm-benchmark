    .text
    .globl cg
    .type cg, @function
# double cg(long nx, long ny, long nz, long iters, const double *b, double *x, double *work)
# stack slots: 0 r, 8 p, 16 Ap, 24 n, 32 rr
cg:
    mov     8(%rsp), %rax
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $40, %rsp
    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14
    mov     %rcx, %r15
    mov     %r8, %rbx
    mov     %r9, %rbp
    mov     %r12, %rcx
    imul    %r13, %rcx
    imul    %r14, %rcx
    mov     %rcx, 24(%rsp)
    mov     %rax, (%rsp)
    lea     (%rax,%rcx,8), %rdx
    mov     %rdx, 8(%rsp)
    lea     (%rdx,%rcx,8), %rdx
    mov     %rdx, 16(%rsp)
    mov     %rbp, %rsi
    mov     %rdx, %rdi
    call    .Lmv
    mov     24(%rsp), %rcx
    mov     (%rsp), %rsi
    mov     8(%rsp), %rdi
    mov     16(%rsp), %rdx
    xor     %eax, %eax
1:
    movsd   (%rbx,%rax,8), %xmm0
    subsd   (%rdx,%rax,8), %xmm0
    movsd   %xmm0, (%rsi,%rax,8)
    movsd   %xmm0, (%rdi,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      1b
    mov     (%rsp), %rdi
    mov     %rdi, %rsi
    mov     24(%rsp), %rcx
    call    .Ldot
    movsd   %xmm0, 32(%rsp)
.Liter:
    test    %r15, %r15
    jz      .Ldone
    movsd   32(%rsp), %xmm1
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jp      2f
    je      .Ldone
2:
    mov     8(%rsp), %rsi
    mov     16(%rsp), %rdi
    call    .Lmv
    mov     8(%rsp), %rdi
    mov     16(%rsp), %rsi
    mov     24(%rsp), %rcx
    call    .Ldot
    movsd   32(%rsp), %xmm2
    divsd   %xmm0, %xmm2
    mov     24(%rsp), %rcx
    mov     8(%rsp), %rdi
    mov     16(%rsp), %rsi
    mov     (%rsp), %rdx
    xor     %eax, %eax
3:
    movsd   (%rdi,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   (%rbp,%rax,8), %xmm0
    movsd   %xmm0, (%rbp,%rax,8)
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%rdx,%rax,8), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      3b
    mov     (%rsp), %rdi
    mov     %rdi, %rsi
    mov     24(%rsp), %rcx
    call    .Ldot
    movapd  %xmm0, %xmm3
    divsd   32(%rsp), %xmm3
    movsd   %xmm0, 32(%rsp)
    mov     24(%rsp), %rcx
    mov     8(%rsp), %rdi
    mov     (%rsp), %rdx
    xor     %eax, %eax
4:
    movsd   (%rdi,%rax,8), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   (%rdx,%rax,8), %xmm0
    movsd   %xmm0, (%rdi,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      4b
    dec     %r15
    jmp     .Liter
.Ldone:
    movsd   32(%rsp), %xmm0
    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

# xmm0 = dot(rdi, rsi, n=rcx)
.Ldot:
    xorpd   %xmm0, %xmm0
    xor     %eax, %eax
5:
    movsd   (%rdi,%rax,8), %xmm1
    mulsd   (%rsi,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    cmp     %rcx, %rax
    jl      5b
    ret

# out(rdi) = A * u(rsi); uses r12=nx r13=ny r14=nz
.Lmv:
    mov     %r13, %rcx
    imul    %r14, %rcx
    mov     $6, %eax
    cvtsi2sd %eax, %xmm7
    xor     %r8d, %r8d
    xor     %r11d, %r11d
.Lmi:
    xor     %r9d, %r9d
.Lmj:
    xor     %r10d, %r10d
.Lmk:
    movsd   (%rsi,%r11,8), %xmm0
    mulsd   %xmm7, %xmm0
    test    %r10, %r10
    jz      1f
    subsd   -8(%rsi,%r11,8), %xmm0
1:
    lea     1(%r10), %rax
    cmp     %r14, %rax
    jge     2f
    subsd   8(%rsi,%r11,8), %xmm0
2:
    test    %r9, %r9
    jz      3f
    mov     %r11, %rax
    sub     %r14, %rax
    subsd   (%rsi,%rax,8), %xmm0
3:
    lea     1(%r9), %rax
    cmp     %r13, %rax
    jge     4f
    lea     (%r11,%r14), %rax
    subsd   (%rsi,%rax,8), %xmm0
4:
    test    %r8, %r8
    jz      5f
    mov     %r11, %rax
    sub     %rcx, %rax
    subsd   (%rsi,%rax,8), %xmm0
5:
    lea     1(%r8), %rax
    cmp     %r12, %rax
    jge     6f
    lea     (%r11,%rcx), %rax
    subsd   (%rsi,%rax,8), %xmm0
6:
    movsd   %xmm0, (%rdi,%r11,8)
    inc     %r11
    inc     %r10
    cmp     %r14, %r10
    jl      .Lmk
    inc     %r9
    cmp     %r13, %r9
    jl      .Lmj
    inc     %r8
    cmp     %r12, %r8
    jl      .Lmi
    ret
    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
