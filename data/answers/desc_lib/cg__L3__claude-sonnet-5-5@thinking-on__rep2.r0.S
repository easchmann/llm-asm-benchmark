    .text
    .globl cg
    .type cg, @function
# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
# Registers during the main body:
#   r15 = nx, r13 = ny, r14 = nz, rbx = N, rbp = ny*nz
#   r8 = b, r9 = x, r10 = r (work), rsi = p (work+N), rdi = Ap (work+2N)
#   xmm8 = current r.r, 0(%rsp) = remaining iterations
cg:
    mov     8(%rsp), %r10
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp
    mov     %rdi, %r15
    mov     %rsi, %r13
    mov     %rdx, %r14
    mov     %rcx, 0(%rsp)
    mov     %r13, %rbp
    imul    %r14, %rbp
    mov     %rbp, %rbx
    imul    %r15, %rbx
    lea     (%r10,%rbx,8), %rsi
    lea     (%rsi,%rbx,8), %rdi
    # Ap = A x
    push    %rsi
    mov     %r9, %rsi
    call    .Lapply
    pop     %rsi
    # r = b - Ap, p = r, rr = r.r
    xor     %eax, %eax
    xorpd   %xmm8, %xmm8
.Linit:
    movsd   (%r8,%rax,8), %xmm0
    subsd   (%rdi,%rax,8), %xmm0
    movsd   %xmm0, (%r10,%rax,8)
    movsd   %xmm0, (%rsi,%rax,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm8
    inc     %rax
    cmp     %rbx, %rax
    jl      .Linit
    cmpq    $0, 0(%rsp)
    jle     .Ldone
.Liter:
    call    .Lapply
    # pAp
    xor     %eax, %eax
    xorpd   %xmm2, %xmm2
.Ldot:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   (%rdi,%rax,8), %xmm0
    addsd   %xmm0, %xmm2
    inc     %rax
    cmp     %rbx, %rax
    jl      .Ldot
    movsd   %xmm8, %xmm3
    divsd   %xmm2, %xmm3            # alpha
    xor     %eax, %eax
    xorpd   %xmm4, %xmm4
.Lupd:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   (%r9,%rax,8), %xmm0
    movsd   %xmm0, (%r9,%rax,8)
    movsd   (%rdi,%rax,8), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   (%r10,%rax,8), %xmm0
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10,%rax,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm4
    inc     %rax
    cmp     %rbx, %rax
    jl      .Lupd
    movsd   %xmm4, %xmm5
    divsd   %xmm8, %xmm5            # beta
    xor     %eax, %eax
.Lp:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   %xmm5, %xmm0
    addsd   (%r10,%rax,8), %xmm0
    movsd   %xmm0, (%rsi,%rax,8)
    inc     %rax
    cmp     %rbx, %rax
    jl      .Lp
    movsd   %xmm4, %xmm8
    decq    0(%rsp)
    jnz     .Liter
.Ldone:
    movsd   %xmm8, %xmm0
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

# apply: out(rdi) = A * in(rsi); clobbers rax, rcx, rdx, r11, r12, xmm0, xmm7
.Lapply:
    mov     $0x4018000000000000, %r12
    movq    %r12, %xmm7
    xor     %eax, %eax
    xor     %r11d, %r11d
.Lai:
    xor     %ecx, %ecx
.Laj:
    xor     %edx, %edx
.Lak:
    movsd   (%rsi,%r11,8), %xmm0
    mulsd   %xmm7, %xmm0
    test    %rdx, %rdx
    jz      1f
    subsd   -8(%rsi,%r11,8), %xmm0
1:
    lea     1(%rdx), %r12
    cmp     %r14, %r12
    jge     2f
    subsd   8(%rsi,%r11,8), %xmm0
2:
    test    %rcx, %rcx
    jz      3f
    mov     %r11, %r12
    sub     %r14, %r12
    subsd   (%rsi,%r12,8), %xmm0
3:
    lea     1(%rcx), %r12
    cmp     %r13, %r12
    jge     4f
    mov     %r11, %r12
    add     %r14, %r12
    subsd   (%rsi,%r12,8), %xmm0
4:
    test    %rax, %rax
    jz      5f
    mov     %r11, %r12
    sub     %rbp, %r12
    subsd   (%rsi,%r12,8), %xmm0
5:
    lea     1(%rax), %r12
    cmp     %r15, %r12
    jge     6f
    mov     %r11, %r12
    add     %rbp, %r12
    subsd   (%rsi,%r12,8), %xmm0
6:
    movsd   %xmm0, (%rdi,%r11,8)
    inc     %r11
    inc     %rdx
    cmp     %r14, %rdx
    jl      .Lak
    inc     %rcx
    cmp     %r13, %rcx
    jl      .Laj
    inc     %rax
    cmp     %r15, %rax
    jl      .Lai
    ret
    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
