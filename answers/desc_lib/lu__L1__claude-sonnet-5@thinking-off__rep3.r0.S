/* lu.S - LU decomposition with partial pivoting (SGETRF-like)
 * long lu(long n, double *A, long *ipiv)
 * SysV x86-64: rdi=n, rsi=A, rdx=ipiv
 */
    .text
    .globl lu
    .type lu, @function

lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    mov     %rdi, %r15          /* n */
    mov     %rsi, %r14          /* A */
    mov     %rdx, %r13          /* ipiv */
    xor     %r12, %r12          /* info = 0 */

    xor     %rbx, %rbx          /* k = 0 */

.k_loop:
    cmp     %r15, %rbx
    jge     .done

    mov     %rbx, %rbp          /* p = k */
    mov     %rbx, %rax
    imul    %r15, %rax
    add     %rbx, %rax
    lea     (%r14,%rax,8), %rcx
    movsd   (%rcx), %xmm0
    movapd  %xmm0, %xmm1
    pxor    %xmm2, %xmm2
    subsd   %xmm0, %xmm2
    maxsd   %xmm2, %xmm1

    mov     %rbx, %r8
    incq    %r8
.pivot_loop:
    cmp     %r15, %r8
    jge     .pivot_done
    mov     %r8, %rax
    imul    %r15, %rax
    add     %rbx, %rax
    lea     (%r14,%rax,8), %rcx
    movsd   (%rcx), %xmm0
    movapd  %xmm0, %xmm3
    pxor    %xmm4, %xmm4
    subsd   %xmm0, %xmm4
    maxsd   %xmm4, %xmm3
    ucomisd %xmm1, %xmm3
    jbe     .pivot_next
    movapd  %xmm3, %xmm1
    mov     %r8, %rbp
.pivot_next:
    inc     %r8
    jmp     .pivot_loop
.pivot_done:

    mov     %rbp, (%r13,%rbx,8)

    mov     %rbp, %rax
    imul    %r15, %rax
    add     %rbx, %rax
    lea     (%r14,%rax,8), %rcx
    movsd   (%rcx), %xmm0
    pxor    %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne     .nonzero_pivot

    test    %r12, %r12
    jnz     .skip_info
    lea     1(%rbx), %r12
.skip_info:
    jmp     .after_swap_scale

.nonzero_pivot:
    cmp     %rbp, %rbx
    je      .no_swap

    mov     %rbx, %r9
    imul    %r15, %r9
    mov     %rbp, %r10
    imul    %r15, %r10
    lea     (%r14,%r9,8), %rsi
    lea     (%r14,%r10,8), %rdi

    xor     %r11, %r11
.swap_loop:
    cmp     %r15, %r11
    jge     .swap_done
    movsd   (%rsi,%r11,8), %xmm0
    movsd   (%rdi,%r11,8), %xmm1
    movsd   %xmm1, (%rsi,%r11,8)
    movsd   %xmm0, (%rdi,%r11,8)
    inc     %r11
    jmp     .swap_loop
.swap_done:
.no_swap:

    mov     %rbx, %rax
    imul    %r15, %rax
    add     %rbx, %rax
    lea     (%r14,%rax,8), %rcx
    movsd   (%rcx), %xmm7

    mov     %rbx, %r8
    incq    %r8
.scale_loop:
    cmp     %r15, %r8
    jge     .scale_done
    mov     %r8, %rax
    imul    %r15, %rax
    add     %rbx, %rax
    lea     (%r14,%rax,8), %rcx
    movsd   (%rcx), %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, (%rcx)
    inc     %r8
    jmp     .scale_loop
.scale_done:

.after_swap_scale:
    mov     %rbx, %r8
    incq    %r8
.update_i_loop:
    cmp     %r15, %r8
    jge     .update_i_done

    mov     %r8, %rax
    imul    %r15, %rax
    add     %rbx, %rax
    lea     (%r14,%rax,8), %rcx
    movsd   (%rcx), %xmm6
    vbroadcastsd %xmm6, %ymm6

    mov     %r8, %r9
    imul    %r15, %r9
    lea     (%r14,%r9,8), %rsi
    mov     %rbx, %r10
    imul    %r15, %r10
    lea     (%r14,%r10,8), %rdi

    mov     %rbx, %r11
    incq    %r11

.update_j_vec:
    mov     %r15, %rax
    sub     %r11, %rax
    cmp     $4, %rax
    jl      .update_j_scalar

    vmovupd (%rsi,%r11,8), %ymm0
    vmovupd (%rdi,%r11,8), %ymm1
    vmulpd  %ymm6, %ymm1, %ymm2
    vsubpd  %ymm2, %ymm0, %ymm3
    vmovupd %ymm3, (%rsi,%r11,8)
    add     $4, %r11
    jmp     .update_j_vec

.update_j_scalar:
    cmp     %r15, %r11
    jge     .update_j_done
    movsd   (%rsi,%r11,8), %xmm0
    movsd   (%rdi,%r11,8), %xmm1
    mulsd   %xmm6, %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi,%r11,8)
    inc     %r11
    jmp     .update_j_scalar

.update_j_done:
    inc     %r8
    jmp     .update_i_loop

.update_i_done:
    inc     %rbx
    jmp     .k_loop

.done:
    vzeroupper
    mov     %r12, %rax
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size lu, .-lu
