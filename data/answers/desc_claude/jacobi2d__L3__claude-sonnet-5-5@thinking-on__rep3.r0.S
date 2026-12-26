    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro PASS src, dst
    lea (\src,%r10), %r11
    lea (\dst,%r10), %r12
    mov $1, %rax
.Lrows\@:
    cmp %rsi, %rax
    jge .Ldone\@
    lea (%r11,%r10), %r13
    mov %r11, %r14
    sub %r10, %r14
    mov $1, %rbx
.Lvec\@:
    lea 4(%rbx), %rcx
    cmp %rsi, %rcx
    jg .Lscal\@
    vmovupd (%r11,%rbx,8), %ymm0
    vaddpd -8(%r11,%rbx,8), %ymm0, %ymm0
    vaddpd 8(%r11,%rbx,8), %ymm0, %ymm0
    vaddpd (%r13,%rbx,8), %ymm0, %ymm0
    vaddpd (%r14,%rbx,8), %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rbx,8)
    add $4, %rbx
    jmp .Lvec\@
.Lscal\@:
    cmp %rsi, %rbx
    jge .Lnext\@
    vmovsd (%r11,%rbx,8), %xmm0
    vaddsd -8(%r11,%rbx,8), %xmm0, %xmm0
    vaddsd 8(%r11,%rbx,8), %xmm0, %xmm0
    vaddsd (%r13,%rbx,8), %xmm0, %xmm0
    vaddsd (%r14,%rbx,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%rbx,8)
    inc %rbx
    jmp .Lscal\@
.Lnext\@:
    add %r10, %r11
    add %r10, %r12
    inc %rax
    jmp .Lrows\@
.Ldone\@:
.endm

jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    mov %rdx, %r8
    mov %rcx, %r9
    mov %rsi, %r10
    shl $3, %r10
    dec %rsi
    vbroadcastsd .Lc02(%rip), %ymm15
.Lt:
    test %rdi, %rdi
    jle .Lend
    PASS %r8, %r9
    PASS %r9, %r8
    dec %rdi
    jmp .Lt
.Lend:
    vzeroupper
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .rodata
    .align 8
.Lc02:
    .double 0.2
    .section .note.GNU-stack,"",@progbits
