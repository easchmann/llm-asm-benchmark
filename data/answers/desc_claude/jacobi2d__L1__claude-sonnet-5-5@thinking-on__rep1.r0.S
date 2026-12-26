    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro SWEEP src, dst
    lea     (\src,%rax), %r12          # src row 1
    mov     %r12, %r11
    sub     %rax, %r11                 # src row 0
    lea     (%r12,%rax), %r13          # src row 2
    lea     (\dst,%rax), %rbx          # dst row 1
    mov     %rsi, %r8
    sub     $2, %r8                    # rows remaining
.Lrow\@:
    mov     $8, %r9
.Lvec\@:
    cmp     %r14, %r9
    jg      .Ltail\@
    vmovupd (%r12,%r9), %ymm0
    vaddpd  -8(%r12,%r9), %ymm0, %ymm0
    vaddpd  8(%r12,%r9), %ymm0, %ymm0
    vaddpd  (%r13,%r9), %ymm0, %ymm0
    vaddpd  (%r11,%r9), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%r9)
    add     $32, %r9
    jmp     .Lvec\@
.Ltail\@:
    cmp     %r10, %r9
    jge     .Ldone\@
    vmovsd  (%r12,%r9), %xmm0
    vaddsd  -8(%r12,%r9), %xmm0, %xmm0
    vaddsd  8(%r12,%r9), %xmm0, %xmm0
    vaddsd  (%r13,%r9), %xmm0, %xmm0
    vaddsd  (%r11,%r9), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r9)
    add     $8, %r9
    jmp     .Ltail\@
.Ldone\@:
    add     %rax, %r11
    add     %rax, %r12
    add     %rax, %r13
    add     %rax, %rbx
    dec     %r8
    jnz     .Lrow\@
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    mov     $0x3FC999999999999A, %rax
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15
    mov     %rsi, %rax
    shl     $3, %rax                   # row stride in bytes
    lea     -8(%rax), %r10             # (n-1)*8
    lea     -32(%r10), %r14            # vector limit
.Lstep:
    SWEEP %rdx, %rcx
    SWEEP %rcx, %rdx
    dec     %rdi
    jnz     .Lstep
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
