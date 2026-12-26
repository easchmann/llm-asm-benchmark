.section .rodata
.align 32
c_0_125:
    .double 0.125, 0.125, 0.125, 0.125
c_0_25:
    .double 0.25, 0.25, 0.25, 0.25

.section .text
.align 16
.globl heat3d
.type heat3d, @function

.macro UPDATE_KERNEL
    /* Initialize running pointers for i-loop (i=1) */
    lea     rsi, [r12 + rbx]      /* center_base_i = src + 1 * n*n*8 */
    lea     rdi, [r13 + rbx]      /* dst_base_i   = dst + 1 * n*n*8 */
    mov     r8, 1                 /* i = 1 */

.i_loop\@:
    /* Initialize running pointers for j-loop (j=1) */
    mov     rax, rsi
    add     rax, rbp              /* center_base = center_base_i + 1 * n*8 */
    mov     rcx, rdi
    add     rcx, rbp              /* dst_base   = dst_base_i   + 1 * n*8 */
    mov     r9, 1                 /* j = 1 */
    mov     rdx, r15
    dec     rdx                   /* rdx = n-1 (j limit) */

.j_loop\@:
    /* Vector loop setup */
    mov     r10, 8                /* k_offset = 8 (k=1) */
    mov     r11, r15
    sub     r11, 2
    shr     r11, 2                /* r11 = vec_count = (n-2) >> 2 */
    test    r11, r11
    jz      .k_scalar_loop\@

.k_vec_loop\@:
    vmovupd ymm0, [rax + r10]             /* center */
    vmovupd ymm1, [rax + rbx + r10]       /* iplus */
    vaddpd  ymm1, [rax - rbx + r10]       /* + iminus */
    vaddpd  ymm1, [rax + rbp + r10]       /* + jplus */
    vaddpd  ymm1, [rax - rbp + r10]       /* + jminus */
    vaddpd  ymm1, [rax + r10 + 8]         /* + kplus */
    vaddpd  ymm1, [rax + r10 - 8]         /* + kminus */
    vmulpd  ymm1, ymm1, ymm14             /* *0.125 */
    vmulpd  ymm0, ymm0, ymm15             /* center *0.25 */
    vaddpd  ymm0, ymm0, ymm1
    vmovupd [rcx + r10], ymm0             /* store to dst */
    add     r10, 32
    dec     r11
    jnz     .k_vec_loop\@

.k_scalar_loop\@:
    /* Scalar remainder loop */
    mov     r11, r15
    sub     r11, 2
    shl     r11, 3                /* r11 = (n-2)*8 (scalar limit offset) */

.k_scalar_loop_label\@:
    cmp     r10, r11
    jg      .k_scalar_done\@
    vmovsd  xmm0, [rax + r10]             /* center */
    vmovsd  xmm1, [rax + rbx + r10]       /* iplus */
    vaddsd  xmm1, [rax - rbx + r10]       /* + iminus */
    vaddsd  xmm1, [rax + rbp + r10]       /* + jplus */
    vaddsd  xmm1, [rax - rbp + r10]       /* + jminus */
    vaddsd  xmm1, [rax + r10 + 8]         /* + kplus */
    vaddsd  xmm1, [rax + r10 - 8]         /* + kminus */
    vmulsd  xmm1, xmm1, xmm14             /* *0.125 */
    vmulsd  xmm0, xmm0, xmm15             /* center *0.25 */
    vaddsd  xmm0, xmm0, xmm1
    vmovsd  [rcx + r10], xmm0
    add     r10, 8
    jmp     .k_scalar_loop_label\@

.k_scalar_done\@:
    /* Next j */
    add     rax, rbp
    add     rcx, rbp
    inc     r9
    cmp     r9, rdx
    jne     .j_loop\@

    /* Next i */
    add     rsi, rbx
    add     rdi, rbx
    inc     r8
    mov     rdx, r15
    dec     rdx                   /* rdx = n-1 (i limit) */
    cmp     r8, rdx
    jne     .i_loop\@
.endm

heat3d:
    /* Save callee-saved registers */
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    mov     r14, rdi              /* tsteps */
    mov     r15, rsi              /* n */
    mov     r12, rdx              /* A (initial src) */
    mov     r13, rcx              /* B (initial dst) */

    /* Compute n*n*8 and n*8 */
    mov     rax, r15
    imul    rax, r15              /* rax = n*n */
    shl     rax, 3                /* rax = n*n*8 */
    mov     rbx, rax              /* rbx = n*n*8 */
    mov     rax, r15
    shl     rax, 3                /* rax = n*8 */
    mov     rbp, rax              /* rbp = n*8 */

    /* Load vector constants */
    vmovapd ymm14, [c_0_125]      /* 0.125 */
    vmovapd ymm15, [c_0_25]       /* 0.25 */

.tstep_loop:
    /* First half-step: B from A (src=r12=A, dst=r13=B) */
    UPDATE_KERNEL
    xchg    r12, r13              /* swap src and dst */

    /* Second half-step: A from B (src=r12=B, dst=r13=A) */
    UPDATE_KERNEL
    xchg    r12, r13              /* swap back for next tstep */

    dec     r14
    jnz     .tstep_loop

    /* Restore callee-saved registers */
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

.size heat3d, .-heat3d
