    .text
    .globl jacobi2d
    .type jacobi2d,@function

# rdi=tsteps, rsi=n, rdx=A, rcx=B
# r9=stride bytes, r10=row i, r12=row i-1, r13=row i+1, r11=dst row i
# rbx=n-1, r8=rows left, rax=column index
.macro SWEEP s, d
    mov     \s, %r12
    lea     (\s,%r9), %r10
    lea     (%r10,%r9), %r13
    lea     (\d,%r9), %r11
    lea     -2(%rsi), %r8
1:                                  # row loop
    mov     $4, %eax                # rax = j+3, j=1
2:
    cmp     %rbx, %rax
    jge     3f
    vmovupd -24(%r10,%rax,8), %ymm0
    vaddpd  -32(%r10,%rax,8), %ymm0, %ymm0
    vaddpd  -16(%r10,%rax,8), %ymm0, %ymm0
    vaddpd  -24(%r13,%rax,8), %ymm0, %ymm0
    vaddpd  -24(%r12,%rax,8), %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, -24(%r11,%rax,8)
    add     $4, %rax
    jmp     2b
3:
    sub     $3, %rax                # rax = j
4:
    cmp     %rbx, %rax
    jge     5f
    vmovsd  (%r10,%rax,8), %xmm0
    vaddsd  -8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r10,%rax,8), %xmm0, %xmm0
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    inc     %rax
    jmp     4b
5:
    add     %r9, %r10
    add     %r9, %r11
    add     %r9, %r12
    add     %r9, %r13
    dec     %r8
    jnz     1b
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    mov     $0x3FC999999999999A, %rax
    vmovq   %rax, %xmm5
    vbroadcastsd %xmm5, %ymm5
    mov     %rsi, %r9
    shl     $3, %r9
    lea     -1(%rsi), %rbx
10:
    SWEEP   %rdx, %rcx
    SWEEP   %rcx, %rdx
    dec     %rdi
    jnz     10b
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size jacobi2d,.-jacobi2d
    .section .note.GNU-stack,"",@progbits
