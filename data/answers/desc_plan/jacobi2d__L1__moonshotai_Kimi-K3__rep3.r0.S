    .text
    .globl jacobi2d
    .type  jacobi2d, @function
jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Lepilogue

    /* r8 = n * 8 (row stride in bytes), r9 = -stride */
    mov     %rsi, %r8
    shl     $3, %r8
    mov     %r8, %r9
    neg     %r9

    /* rbp = w = n - 2 (interior width = interior height) */
    lea     -2(%rsi), %rbp

    /* ymm15 = (0.2, 0.2, 0.2, 0.2) */
    vbroadcastsd .LC0(%rip), %ymm15

    /* r12 = source base, r13 = destination base (first sweep: A -> B) */
    mov     %rdx, %r12
    mov     %rcx, %r13

.Ltsteps_loop:
    mov     $2, %r14

.Lsweep_loop:
    /* Point cursors at element (1, 1) of source and destination */
    lea     8(%r12, %r8), %r10
    lea     8(%r13, %r8), %r11

    mov     %rbp, %rbx          /* interior rows remaining */

.Lrow_loop:
    mov     %rbp, %r15          /* interior columns remaining in row */

    cmp     $4, %r15
    jb      .Lscalar_cols

.Lvec4_loop:
    /* dst[i][j:j+3] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
                              + src[i+1][j] + src[i-1][j]) */
    vmovupd (%r10), %ymm0
    vaddpd  -8(%r10), %ymm0, %ymm0
    vaddpd   8(%r10), %ymm0, %ymm0
    vaddpd   (%r10, %r8), %ymm0, %ymm0
    vaddpd   (%r10, %r9), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    add     $32, %r10
    add     $32, %r11
    sub     $4, %r15
    cmp     $4, %r15
    jae     .Lvec4_loop

.Lscalar_cols:
    test    %r15, %r15
    jz      .Lrow_done

.Lscalar_loop:
    vmovsd  (%r10), %xmm0
    vaddsd  -8(%r10), %xmm0, %xmm0
    vaddsd   8(%r10), %xmm0, %xmm0
    vaddsd   (%r10, %r8), %xmm0, %xmm0
    vaddsd   (%r10, %r9), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    add     $8, %r10
    add     $8, %r11
    dec     %r15
    jne     .Lscalar_loop

.Lrow_done:
    /* Skip last border element of this row and first of next row */
    add     $16, %r10
    add     $16, %r11
    dec     %rbx
    jne     .Lrow_loop

    /* Swap source and destination for the second sweep (B -> A) */
    xchg    %r12, %r13

    dec     %r14
    jne     .Lsweep_loop

    dec     %rdi
    jne     .Ltsteps_loop

.Lepilogue:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
