# long lu(long n, double *A, long *ipiv)
#
# rdi = n, rsi = A, rdx = ipiv

.text
.globl lu
.type lu,@function
lu:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov %rdi, %r12          # n
    mov %rsi, %r13          # A
    mov %rdx, %r14          # ipiv
    xor %r15, %r15          # info = 0

    test %r12, %r12
    jle .Ldone

    sub $16, %rsp
    movq $0x7fffffffffffffff, %rax
    mov %rax, (%rsp)
    mov %rax, 8(%rsp)
    movdqu (%rsp), %xmm15
    add $16, %rsp

    xor %rbx, %rbx           # k = 0

.Lkloop:
    cmp %rbx, %r12
    jle .Lkdone

    mov %rbx, %rbp           # p = k

    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %rcx
    movsd (%rcx), %xmm0
    andpd %xmm15, %xmm0

    lea 1(%rbx), %rsi
    mov %rsi, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %rdx

.Lifind:
    cmp %rsi, %r12
    jle .Lifinddone
    movsd (%rdx), %xmm1
    andpd %xmm15, %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lifind_next
    movapd %xmm1, %xmm0
    mov %rsi, %rbp
.Lifind_next:
    inc %rsi
    lea (%rdx,%r12,8), %rdx
    jmp .Lifind
.Lifinddone:

    mov %rbp, (%r14,%rbx,8)

    mov %rbp, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %rcx
    movsd (%rcx), %xmm0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lsingular

    cmp %rbp, %rbx
    je .Lnoswap

    mov %rbx, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %r8
    mov %rbp, %rax
    imul %r12, %rax
    lea (%r13,%rax,8), %r9

    xor %rdi, %rdi
.Lswaploop:
    cmp %rdi, %r12
    jle .Lswapdone
    movsd (%r8,%rdi,8), %xmm2
    movsd (%r9,%rdi,8), %xmm3
    movsd %xmm3, (%r8,%rdi,8)
    movsd %xmm2, (%r9,%rdi,8)
    inc %rdi
    jmp .Lswaploop
.Lswapdone:

.Lnoswap:
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %r10
    movsd (%r10), %xmm4

    lea 1(%rbx), %rsi
    mov %rsi, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %rdx
.Ldivloop:
    cmp %rsi, %r12
    jle .Ldivdone
    movsd (%rdx), %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, (%rdx)
    inc %rsi
    lea (%rdx,%r12,8), %rdx
    jmp .Ldivloop
.Ldivdone:
    jmp .Lupdate

.Lsingular:
    test %r15, %r15
    jnz .Lupdate
    lea 1(%rbx), %r15

.Lupdate:
    lea 1(%rbx), %rsi

    mov %rbx, %r11
    imul %r12, %r11
    add %rbx, %r11
    inc %r11
    lea (%r13,%r11,8), %r9

.Liloop2:
    cmp %rsi, %r12
    jle .Liloop2done

    mov %rsi, %rax
    imul %r12, %rax
    add %rbx, %rax
    lea (%r13,%rax,8), %rcx
    movsd (%rcx), %xmm6

    lea 8(%rcx), %r8

    mov %r9, %rdx
    mov %r8, %rdi

    lea 1(%rbx), %rcx
    mov %r12, %r10
    sub %rcx, %r10

    vmovddup %xmm6, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    mov %r10, %r11
.Ljloop_avx:
    cmp $4, %r11
    jl .Ljloop_tail
    vmovupd (%rdx), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd %ymm0, %ymm1, %ymm3
    vsubpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    add $32, %rdx
    add $32, %rdi
    sub $4, %r11
    jmp .Ljloop_avx
.Ljloop_tail:
    test %r11, %r11
    jz .Ljloop_done
.Ljloop_scalar:
    movsd (%rdx), %xmm1
    movsd (%rdi), %xmm2
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm2
    movsd %xmm2, (%rdi)
    add $8, %rdx
    add $8, %rdi
    dec %r11
    jnz .Ljloop_scalar
.Ljloop_done:

    inc %rsi
    jmp .Liloop2

.Liloop2done:

    inc %rbx
    jmp .Lkloop

.Lkdone:
.Ldone:
    mov %r15, %rax

    vzeroupper
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size lu,.-lu
