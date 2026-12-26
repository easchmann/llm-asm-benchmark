    .section .rodata
    .align 8
.Lsix:
    .double 6.0

    .text
    .globl cg
    .type cg, @function

/* APPLY: dst[] = A * src[]; src pointer in %rsi, dst pointer in %rdi.
   Uses r12=nx, r13=ny, r14=nz, rcx=sx bytes, rdx=sy bytes.
   Clobbers rsi, rdi, r8, r10, r11, rax, xmm0. */
.macro APPLY
    xor     %r10, %r10
1:
    xor     %r11, %r11
2:
    xor     %eax, %eax
3:
    movsd   (%rsi), %xmm0
    mulsd   .Lsix(%rip), %xmm0
    test    %r10, %r10
    jz      4f
    mov     %rsi, %r8
    sub     %rcx, %r8
    subsd   (%r8), %xmm0
4:
    lea     1(%r10), %r8
    cmp     %r12, %r8
    jae     5f
    subsd   (%rsi,%rcx), %xmm0
5:
    test    %r11, %r11
    jz      6f
    mov     %rsi, %r8
    sub     %rdx, %r8
    subsd   (%r8), %xmm0
6:
    lea     1(%r11), %r8
    cmp     %r13, %r8
    jae     7f
    subsd   (%rsi,%rdx), %xmm0
7:
    test    %rax, %rax
    jz      8f
    subsd   -8(%rsi), %xmm0
8:
    lea     1(%rax), %r8
    cmp     %r14, %r8
    jae     9f
    subsd   8(%rsi), %xmm0
9:
    movsd   %xmm0, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    inc     %rax
    cmp     %r14, %rax
    jb      3b
    inc     %r11
    cmp     %r13, %r11
    jb      2b
    inc     %r10
    cmp     %r12, %r10
    jb      1b
.endm

cg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     56(%rsp), %rbp          /* work -> r */
    sub     $24, %rsp

    mov     %rdi, %r12              /* nx */
    mov     %rsi, %r13              /* ny */
    mov     %rdx, %r14              /* nz */
    mov     %rcx, %r15              /* iters */
    mov     %r8, 0(%rsp)            /* b */

    mov     %r12, %rbx
    imul    %r13, %rbx
    imul    %r14, %rbx              /* N */

    lea     (%rbp,%rbx,8), %rax
    mov     %rax, 8(%rsp)           /* p */
    lea     (%rax,%rbx,8), %rax
    mov     %rax, 16(%rsp)          /* q */

    mov     %r14, %rdx
    shl     $3, %rdx                /* sy = nz*8 */
    mov     %r13, %rcx
    imul    %rdx, %rcx              /* sx = ny*nz*8 */

    /* q = A x */
    mov     %r9, %rsi
    mov     16(%rsp), %rdi
    APPLY

    /* r = b - q; p = r; rr = r.r */
    mov     0(%rsp), %rsi
    mov     16(%rsp), %rdi
    mov     8(%rsp), %r8
    xor     %eax, %eax
    xorpd   %xmm1, %xmm1
.Linit:
    movsd   (%rsi,%rax,8), %xmm0
    subsd   (%rdi,%rax,8), %xmm0
    movsd   %xmm0, (%rbp,%rax,8)
    movsd   %xmm0, (%r8,%rax,8)
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm1
    inc     %rax
    cmp     %rbx, %rax
    jb      .Linit

    test    %r15, %r15
    jz      .Ldone

.Liter:
    /* q = A p */
    mov     8(%rsp), %rsi
    mov     16(%rsp), %rdi
    APPLY

    /* pAp */
    mov     8(%rsp), %rsi
    mov     16(%rsp), %rdi
    xor     %eax, %eax
    xorpd   %xmm2, %xmm2
.Ldot:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   (%rdi,%rax,8), %xmm0
    addsd   %xmm0, %xmm2
    inc     %rax
    cmp     %rbx, %rax
    jb      .Ldot

    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3            /* alpha */

    /* x += alpha p; r -= alpha q; rrnew = r.r */
    xor     %eax, %eax
    xorpd   %xmm4, %xmm4
.Lupd:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   (%r9,%rax,8), %xmm0
    movsd   %xmm0, (%r9,%rax,8)
    movsd   (%rdi,%rax,8), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   (%rbp,%rax,8), %xmm5
    subsd   %xmm0, %xmm5
    movsd   %xmm5, (%rbp,%rax,8)
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm4
    inc     %rax
    cmp     %rbx, %rax
    jb      .Lupd

    movapd  %xmm4, %xmm6
    divsd   %xmm1, %xmm6            /* beta */

    /* p = r + beta p */
    xor     %eax, %eax
.Lpup:
    movsd   (%rsi,%rax,8), %xmm0
    mulsd   %xmm6, %xmm0
    addsd   (%rbp,%rax,8), %xmm0
    movsd   %xmm0, (%rsi,%rax,8)
    inc     %rax
    cmp     %rbx, %rax
    jb      .Lpup

    movapd  %xmm4, %xmm1
    dec     %r15
    jnz     .Liter

.Ldone:
    movapd  %xmm1, %xmm0
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
