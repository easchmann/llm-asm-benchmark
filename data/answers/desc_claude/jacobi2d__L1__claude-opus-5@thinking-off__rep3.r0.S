/* call-id: 624896
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15           /* tsteps */
    mov     %rsi, %r14
    shl     $3, %r14             /* row stride bytes = n*8 */
    mov     %rsi, %r13
    sub     $2, %r13             /* n-2 */
    mov     %r13, %r12
    and     $-4, %r12            /* vector trip count */

    vbroadcastsd  c02(%rip), %ymm15

.Ltstep_loop:
    mov     %rdx, %r8            /* src = A */
    mov     %rcx, %r9            /* dst = B */
    mov     $1, %rbx
.Lp1_row:
    cmp     %r13, %rbx
    jg      .Lp1_done
    mov     %rbx, %rax
    imul    %r14, %rax
    add     %r8, %rax
    mov     %rax, %r10
    sub     %r14, %r10
    mov     %rax, %r11
    add     %r14, %r11
    mov     %rbx, %rdi
    imul    %r14, %rdi
    add     %r9, %rdi
    xor     %rsi, %rsi
    test    %r12, %r12
    jz      .Lp1_tail
.Lp1_vec:
    cmp     %r12, %rsi
    jge     .Lp1_tail
    lea     8(,%rsi,8), %rbp
    vmovupd (%rax,%rbp), %ymm0
    vaddpd  -8(%rax,%rbp), %ymm0, %ymm0
    vaddpd  8(%rax,%rbp), %ymm0, %ymm0
    vaddpd  (%r11,%rbp), %ymm0, %ymm0
    vaddpd  (%r10,%rbp), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rbp)
    add     $4, %rsi
    jmp     .Lp1_vec
.Lp1_tail:
    cmp     %r13, %rsi
    jge     .Lp1_next
    lea     8(,%rsi,8), %rbp
    vmovsd  (%rax,%rbp), %xmm0
    vaddsd  -8(%rax,%rbp), %xmm0, %xmm0
    vaddsd  8(%rax,%rbp), %xmm0, %xmm0
    vaddsd  (%r11,%rbp), %xmm0, %xmm0
    vaddsd  (%r10,%rbp), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rbp)
    inc     %rsi
    jmp     .Lp1_tail
.Lp1_next:
    inc     %rbx
    jmp     .Lp1_row
.Lp1_done:

    mov     %rcx, %r8            /* src = B */
    mov     %rdx, %r9            /* dst = A */
    mov     $1, %rbx
.Lp2_row:
    cmp     %r13, %rbx
    jg      .Lp2_done
    mov     %rbx, %rax
    imul    %r14, %rax
    add     %r8, %rax
    mov     %rax, %r10
    sub     %r14, %r10
    mov     %rax, %r11
    add     %r14, %r11
    mov     %rbx, %rdi
    imul    %r14, %rdi
    add     %r9, %rdi
    xor     %rsi, %rsi
    test    %r12, %r12
    jz      .Lp2_tail
.Lp2_vec:
    cmp     %r12, %rsi
    jge     .Lp2_tail
    lea     8(,%rsi,8), %rbp
    vmovupd (%rax,%rbp), %ymm0
    vaddpd  -8(%rax,%rbp), %ymm0, %ymm0
    vaddpd  8(%rax,%rbp), %ymm0, %ymm0
    vaddpd  (%r11,%rbp), %ymm0, %ymm0
    vaddpd  (%r10,%rbp), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rbp)
    add     $4, %rsi
    jmp     .Lp2_vec
.Lp2_tail:
    cmp     %r13, %rsi
    jge     .Lp2_next
    lea     8(,%rsi,8), %rbp
    vmovsd  (%rax,%rbp), %xmm0
    vaddsd  -8(%rax,%rbp), %xmm0, %xmm0
    vaddsd  8(%rax,%rbp), %xmm0, %xmm0
    vaddsd  (%r11,%rbp), %xmm0, %xmm0
    vaddsd  (%r10,%rbp), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rbp)
    inc     %rsi
    jmp     .Lp2_tail
.Lp2_next:
    inc     %rbx
    jmp     .Lp2_row
.Lp2_done:

    dec     %r15
    jnz     .Ltstep_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  8
c02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
