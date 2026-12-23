    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro PASS src, dst
    mov     $1, %r8
.Lrow\@:
    mov     %r8, %rax
    imul    %r9, %rax
    lea     (\src,%rax), %r10
    lea     (\dst,%rax), %r11
    lea     (%r10,%r9), %r12
    mov     %r10, %r13
    sub     %r9, %r13
    mov     $1, %rax
.Lvec\@:
    lea     4(%rax), %r14
    cmp     %rbx, %r14
    jg      .Ltail\@
    vmovupd (%r10,%rax,8), %ymm0
    vaddpd  -8(%r10,%rax,8), %ymm0, %ymm0
    vaddpd  8(%r10,%rax,8), %ymm0, %ymm0
    vaddpd  (%r12,%rax,8), %ymm0, %ymm0
    vaddpd  (%r13,%rax,8), %ymm0, %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    add     $4, %rax
    jmp     .Lvec\@
.Ltail\@:
    cmp     %rbx, %rax
    jge     .Lnext\@
    vmovsd  (%r10,%rax,8), %xmm0
    vaddsd  -8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    inc     %rax
    jmp     .Ltail\@
.Lnext\@:
    inc     %r8
    cmp     %rbx, %r8
    jl      .Lrow\@
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    vbroadcastsd .Lc02(%rip), %ymm1
    lea     -1(%rsi), %rbx
    lea     (,%rsi,8), %r9
.Lt:
    PASS    %rdx, %rcx
    PASS    %rcx, %rdx
    dec     %rdi
    jnz     .Lt
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .section .rodata
    .align 8
.Lc02:
    .double 0.2
    .section .note.GNU-stack,"",@progbits
