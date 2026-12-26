/* heat3d: 3D heat equation, two stencil passes per time step.
 * AT&T syntax, x86-64 System V, uses AVX (SSE scalar remainder).
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 */

    .text
    .globl heat3d
    .type heat3d, @function

/* Macro PASS src, dst:
 *   dst[i][j][k] = 0.125*(src[i+1][j][k] - 2*src[i][j][k] + src[i-1][j][k])
 *                + 0.125*(src[i][j+1][k] - 2*src[i][j][k] + src[i][j-1][k])
 *                + 0.125*(src[i][j][k+1] - 2*src[i][j][k] + src[i][j][k-1])
 *                + src[i][j][k]
 * for 1 <= i,j,k <= n-2. Evaluation order matches the C expression exactly.
 *
 * Register usage inside macro:
 *   rsi = i counter, rax = j counter, rcx = k counters
 *   r8..r11, rdx, rdi = element pointers, ymm0..ymm6 scratch, ymm5 = 0.125
 *   r13 = n, r14 = 8*n (row bytes), r15 = 8*n*n (plane bytes), \src/\dst arrays
 */
    .macro PASS src, dst
    mov rsi, 1                       /* i = 1 */
.Li_loop_\@:
    mov rax, 1                       /* j = 1 */
.Lj_loop_\@:
    /* --- pointer setup for row (i, j) --- */
    mov rcx, rsi
    imul rcx, r15                    /* i * planebytes */
    mov r8, rax
    imul r8, r14                     /* j * rowbytes */
    add r8, rcx                      /* byte offset of element (i,j,0) */
    lea rdi, [\dst + r8 + 8]         /* &dst[i][j][1] */
    lea r8, [\src + r8 + 8]          /* &src[i][j][1] */
    lea r9, [r8 + r15]               /* &src[i+1][j][1] */
    mov r10, r8
    sub r10, r15                     /* &src[i-1][j][1] */
    mov r11, r8
    add r11, r14                     /* &src[i][j+1][1] */
    mov rdx, r8
    sub rdx, r14                     /* &src[i][j-1][1] */

    /* --- vectorized k loop: 4 doubles per iteration --- */
    mov rcx, r13
    sub rcx, 2                       /* cnt = n-2 interior elements */
    shr rcx, 2                       /* number of full 4-wide groups */
    jz .LnoV_\@
.Lv_loop_\@:
    vmovupd ymm0, [r8]               /* c = src[i][j][k..k+3] */
    vaddpd  ymm4, ymm0, ymm0         /* 2c */
    /* term 1: 0.125*((src[i+1] - 2c) + src[i-1]) */
    vmovupd ymm1, [r9]
    vsubpd  ymm1, ymm1, ymm4
    vmovupd ymm2, [r10]
    vaddpd  ymm1, ymm1, ymm2
    vmulpd  ymm1, ymm1, ymm5
    /* term 2: 0.125*((src[j+1] - 2c) + src[j-1]) */
    vmovupd ymm2, [r11]
    vsubpd  ymm2, ymm2, ymm4
    vmovupd ymm3, [rdx]
    vaddpd  ymm2, ymm2, ymm3
    vmulpd  ymm2, ymm2, ymm5
    /* term 3: 0.125*((src[k+1] - 2c) + src[k-1]) */
    vmovupd ymm3, [r8+8]
    vsubpd  ymm3, ymm3, ymm4
    vmovupd ymm6, [r8-8]
    vaddpd  ymm3, ymm3, ymm6
    vmulpd  ymm3, ymm3, ymm5
    /* sum terms, add c, store */
    vaddpd  ymm1, ymm1, ymm2
    vaddpd  ymm1, ymm1, ymm3
    vaddpd  ymm1, ymm1, ymm0
    vmovupd [rdi], ymm1
    add r8, 32
    add r9, 32
    add r10, 32
    add r11, 32
    add rdx, 32
    add rdi, 32
    dec rcx
    jnz .Lv_loop_\@
.LnoV_\@:
    /* --- scalar tail: remaining (n-2) & 3 elements --- */
    mov rcx, r13
    sub rcx, 2
    and rcx, 3
    jz .LnoT_\@
.Ls_loop_\@:
    vmovsd xmm0, [r8]                /* c */
    vaddsd xmm4, xmm0, xmm0          /* 2c */
    vmovsd xmm1, [r9]
    vsubsd xmm1, xmm1, xmm4
    vmovsd xmm2, [r10]
    vaddsd xmm1, xmm1, xmm2
    vmulsd xmm1, xmm1, xmm5
    vmovsd xmm2, [r11]
    vsubsd xmm2, xmm2, xmm4
    vmovsd xmm3, [rdx]
    vaddsd xmm2, xmm2, xmm3
    vmulsd xmm2, xmm2, xmm5
    vmovsd xmm3, [r8+8]
    vsubsd xmm3, xmm3, xmm4
    vmovsd xmm6, [r8-8]
    vaddsd xmm3, xmm3, xmm6
    vmulsd xmm3, xmm3, xmm5
    vaddsd xmm1, xmm1, xmm2
    vaddsd xmm1, xmm1, xmm3
    vaddsd xmm1, xmm1, xmm0
    vmovsd [rdi], xmm1
    add r8, 8
    add r9, 8
    add r10, 8
    add r11, 8
    add rdx, 8
    add rdi, 8
    dec rcx
    jnz .Ls_loop_\@
.LnoT_\@:
    /* j loop control: continue while j < n-1 */
    inc rax
    mov rcx, r13
    sub rcx, 1
    cmp rax, rcx
    jl .Lj_loop_\@
    /* i loop control: continue while i < n-1 */
    inc rsi
    mov rcx, r13
    sub rcx, 1
    cmp rsi, rcx
    jl .Li_loop_\@
    .endm

heat3d:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15

    mov rbp, rdi                     /* tsteps */
    mov r13, rsi                     /* n */
    mov rbx, rdx                     /* A */
    mov r12, rcx                     /* B */
    mov r14, rsi
    shl r14, 3                       /* row bytes   = 8*n */
    mov rax, r13
    imul rax, r14
    mov r15, rax                     /* plane bytes = 8*n*n */

    vbroadcastsd ymm5, .LC125(%rip)  /* ymm5 = 0.125 broadcast */

.Ltime_loop:
    PASS rbx, r12                    /* A -> B */
    PASS r12, rbx                    /* B -> A */
    dec rbp
    jnz .Ltime_loop

    vzeroupper
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC125:
    .quad 0x3fc0000000000000         /* 0.125 */
