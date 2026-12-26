    .text
    .globl cg
    .type cg, @function

# APPLYA src, dst : dst = A * src  (7-point Laplacian, zero Dirichlet)
# Uses: r12=nx, r13=ny, r14=nz, r11=i-stride bytes, rcx=j-stride bytes
# Clobbers: rax, rdx, rsi, r8, r9, r10, xmm0
.macro APPLYA src, dst
    mov     \src, %rax
    mov     \dst, %rdx
    xor     %r8d, %r8d
.Li\@:
    xor     %r9d, %r9d
.Lj\@:
    xor     %r10d, %r10d
.Lk\@:
    movsd   (%rax), %xmm0
    mulsd   .Lsix(%rip), %xmm0
    test    %r8, %r8
    jz      1f
    mov     %rax, %rsi
    sub     %r11, %rsi
    subsd   (%rsi), %xmm0
1:
    lea     1(%r8), %rsi
    cmp     %r12, %rsi
    jae     2f
    subsd   (%rax,%r11), %xmm0
2:
    test    %r9, %r9
    jz      3f
    mov     %rax, %rsi
    sub     %rcx, %rsi
    subsd   (%rsi), %xmm0
3:
    lea     1(%r9), %rsi
    cmp     %r13, %rsi
    jae     4f
    subsd   (%rax,%rcx), %xmm0
4:
    test    %r10, %r10
    jz      5f
    subsd   -8(%rax), %xmm0
5:
    lea     1(%r10), %rsi
    cmp     %r14, %rsi
    jae     6f
    subsd   8(%rax), %xmm0
6:
    movsd   %xmm0, (%rdx)
    add     $8, %rax
    add     $8, %rdx
    inc     %r10
    cmp     %r14, %r10
    jb      .Lk\@
    inc     %r9
    cmp     %r13, %r9
    jb      .Lj\@
    inc     %r8
    cmp     %r12, %r8
    jb      .Li\@
.endm

cg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $40, %rsp
    # locals: 0=N, 8=r, 16=p, 24=q, 32=rr ; work at 96(%rsp)

    mov     %rdi, %r12          # nx
    mov     %rsi, %r13          # ny
    mov     %rdx, %r14          # nz
    mov     %rcx, %r15          # iters
    mov     %r8, %rbx           # b
    mov     %r9, %rbp           # x

    mov     96(%rsp), %rax      # work
    mov     %r13, %rcx
    imul    %r14, %rcx          # ny*nz
    mov     %rcx, %r11
    imul    %r12, %r11          # N
    mov     %r11, 0(%rsp)
    mov     %rax, 8(%rsp)       # r
    lea     (%rax,%r11,8), %rdx
    mov     %rdx, 16(%rsp)      # p
    lea     (%rdx,%r11,8), %rdx
    mov     %rdx, 24(%rsp)      # q

    shl     $3, %rcx
    mov     %rcx, %r11          # i-stride bytes = ny*nz*8
    lea     (,%r14,8), %rcx     # j-stride bytes = nz*8

    # q = A x
    APPLYA  %rbp, 24(%rsp)

    # r = b - q ; p = r ; rr = r.r
    mov     0(%rsp), %r8
    mov     8(%rsp), %rdi
    mov     16(%rsp), %rsi
    mov     24(%rsp), %rdx
    xor     %eax, %eax
    pxor    %xmm1, %xmm1
.Linit:
    movsd   (%rbx,%rax,8), %xmm0
    subsd   (%rdx,%rax,8), %xmm0
    movsd   %xmm0, (%rdi,%rax,8)
    movsd   %xmm0, (%rsi,%rax,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm1
    inc     %rax
    cmp     %r8, %rax
    jb      .Linit
    movsd   %xmm1, 32(%rsp)

.Liter:
    test    %r15, %r15
    jz      .Ldone

    # q = A p
    APPLYA  16(%rsp), 24(%rsp)

    mov     0(%rsp), %r8
    mov     8(%rsp), %rdi       # r
    mov     16(%rsp), %rsi      # p
    mov     24(%rsp), %rdx      # q

    # pAp = p.q
    xor     %eax, %eax
    pxor    %xmm1, %xmm1
.Ldot:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   (%rdx,%rax,8), %xmm0
    addsd   %xmm0, %xmm1
    inc     %rax
    cmp     %r8, %rax
    jb      .Ldot

    movsd   32(%rsp), %xmm2
    divsd   %xmm1, %xmm2        # alpha

    # x += alpha p ; r -= alpha q ; rrnew = r.r
    xor     %eax, %eax
    pxor    %xmm3, %xmm3
.Lupd:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   (%rbp,%rax,8), %xmm0
    movsd   %xmm0, (%rbp,%rax,8)
    movsd   (%rdx,%rax,8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%rdi,%rax,8), %xmm4
    subsd   %xmm0, %xmm4
    movsd   %xmm4, (%rdi,%rax,8)
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm3
    inc     %rax
    cmp     %r8, %rax
    jb      .Lupd

    movapd  %xmm3, %xmm6
    divsd   32(%rsp), %xmm6     # beta
    movsd   %xmm3, 32(%rsp)     # rr = rrnew

    # p = r + beta p
    xor     %eax, %eax
.Lpup:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   (%rdi,%rax,8), %xmm0
    movsd   %xmm0, (%rsi,%rax,8)
    inc     %rax
    cmp     %r8, %rax
    jb      .Lpup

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
    .size cg, .-cg

    .section .rodata
    .align 8
.Lsix:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
