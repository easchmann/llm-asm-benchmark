    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function

# One sweep: dst[i][j] = 0.2*(s[i][j]+s[i][j-1]+s[i][j+1]+s[i+1][j]+s[i-1][j])
# Uses: r8 = n*8 (row stride), r12 = n-1 (j limit)
# Clobbers: rax, r9, r10, r11, r13, r14, rbx, ymm0
.macro SWEEP src, dst
    mov     \src, %r10
    add     %r8, %r10              # src row 1
    mov     \dst, %r11
    add     %r8, %r11              # dst row 1
    lea     -1(%r12), %r13         # n-2 rows
.Lrow\@:
    mov     %r10, %r14
    sub     %r8, %r14              # up row
    lea     (%r10,%r8), %rbx       # down row
    mov     $1, %eax               # j = 1
.Lvec\@:
    lea     4(%rax), %r9
    cmp     %r12, %r9
    jg      .Ltail\@
    vmovupd   (%r10,%rax,8), %ymm0
    vaddpd  -8(%r10,%rax,8), %ymm0, %ymm0
    vaddpd   8(%r10,%rax,8), %ymm0, %ymm0
    vaddpd    (%rbx,%rax,8), %ymm0, %ymm0
    vaddpd    (%r14,%rax,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    mov     %r9, %rax
    jmp     .Lvec\@
.Ltail\@:
    cmp     %r12, %rax
    jge     .Lrowend\@
    vmovsd    (%r10,%rax,8), %xmm0
    vaddsd  -8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd   8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd    (%rbx,%rax,8), %xmm0, %xmm0
    vaddsd    (%r14,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    inc     %rax
    jmp     .Ltail\@
.Lrowend\@:
    add     %r8, %r10
    add     %r8, %r11
    dec     %r13
    jnz     .Lrow\@
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    test    %rdi, %rdi
    jle     .Ldone
    cmp     $3, %rsi
    jl      .Ldone

    lea     0(,%rsi,8), %r8        # row stride in bytes
    lea     -1(%rsi), %r12         # j limit = n-1
    vbroadcastsd .Lc02(%rip), %ymm15

.Ltloop:
    SWEEP   %rdx, %rcx             # A -> B
    SWEEP   %rcx, %rdx             # B -> A
    dec     %rdi
    jnz     .Ltloop

    vzeroupper
.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
