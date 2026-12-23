/* heat3d.S - 3D heat equation solver with AVX2 vectorization */
/* Implements void heat3d(long tsteps, long n, double *A, double *B) */

.section .text
.globl heat3d
.type heat3d, @function

/* Macro for one update pass: src in r14, dst in r15.
   Uses caller-saved registers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
   Preserves callee-saved: rbx (n), rbp (tsteps), r12 (stride_i), r13 (stride_j), r14, r15.
   Requires ymm0 = 0.125, ymm1 = 0.25. */
.macro HEAT_KERNEL
    /* Compute n_minus_2 = n - 2 (rbx holds n) */
    mov     r8, rbx
    sub     r8, 2                /* r8 = n_minus_2 */

    /* Base pointers for i=1 */
    mov     rax, r14
    add     rax, r12             /* base_i_src = src + stride_i */
    mov     rcx, r15
    add     rcx, r12             /* base_i_dst = dst + stride_i */

    /* i loop (1 .. n_minus_2) */
    mov     rsi, 1
.Li_loop\@:
    /* Base pointers for j=1 */
    mov     rdx, rax
    add     rdx, r13             /* base_ij_src = base_i_src + stride_j */
    mov     r10, rcx
    add     r10, r13             /* base_ij_dst = base_i_dst + stride_j */

    /* j loop (1 .. n_minus_2) */
    mov     rdi, 1
.Lj_loop\@:
    /* Pointers for k=1 */
    lea     r11, [rdx + 8]       /* base_k_src = base_ij_src + 8 */
    lea     r9,  [r10 + 8]       /* base_k_dst = base_ij_dst + 8 */

    /* Vector loop: process 4 doubles at a time while k <= n_minus_2-3 */
    cmp     r8, 3
    jle     .Lvector_done\@      /* skip if n_minus_2 <= 3 */

    /* max_start = base_ij_src + (n_minus_2-3)*8 */
    lea     r10, [rdx + r8*8 - 24]
.Lvector_loop\@:
    /* Load center and six neighbors */
    vmovupd ymm2, [r11]              /* center */
    vmovupd ymm3, [r11 - 8]          /* left   */
    vmovupd ymm4, [r11 + 8]          /* right  */
    vmovupd ymm5, [r11 - r13]        /* down   */
    vmovupd ymm6, [r11 + r13]        /* up     */
    vmovupd ymm7, [r11 - r12]        /* back   */
    vmovupd ymm8, [r11 + r12]        /* front  */

    /* Sum neighbors */
    vaddpd  ymm3, ymm3, ymm4
    vaddpd  ymm3, ymm3, ymm5
    vaddpd  ymm3, ymm3, ymm6
    vaddpd  ymm3, ymm3, ymm7
    vaddpd  ymm3, ymm3, ymm8

    /* 0.125 * sum + 0.25 * center */
    vmulpd  ymm3, ymm3, ymm0         /* ymm0 = 0.125 */
    vmulpd  ymm2, ymm2, ymm1         /* ymm1 = 0.25 */
    vaddpd  ymm3, ymm3, ymm2

    /* Store result */
    vmovupd [r9], ymm3

    /* Advance to next 4 elements */
    add     r11, 32
    add     r9,  32
    cmp     r11, r10
    jle     .Lvector_loop\@

.Lvector_done\@:
    /* Tail loop for remaining 1-3 elements */
    lea     r10, [rdx + r8*8]      /* end_ptr = base_ij_src + n_minus_2*8 */
.Ltail_loop\@:
    cmp     r11, r10
    jg      .Ltail_done\@

    /* Scalar computation for one element */
    vmovsd  xmm2, [r11]            /* center */
    vmovsd  xmm3, [r11 - 8]        /* left   */
    vmovsd  xmm4, [r11 + 8]        /* right  */
    vmovsd  xmm5, [r11 - r13]      /* down   */
    vmovsd  xmm6, [r11 + r13]      /* up     */
    vmovsd  xmm7, [r11 - r12]      /* back   */
    vmovsd  xmm8, [r11 + r12]      /* front  */

    vaddsd  xmm3, xmm3, xmm4
    vaddsd  xmm3, xmm3, xmm5
    vaddsd  xmm3, xmm3, xmm6
    vaddsd  xmm3, xmm3, xmm7
    vaddsd  xmm3, xmm3, xmm8

    vmulsd  xmm3, xmm3, xmm0       /* xmm0 holds 0.125 */
    vmulsd  xmm2, xmm2, xmm1       /* xmm1 holds 0.25  */
    vaddsd  xmm3, xmm3, xmm2

    vmovsd  [r9], xmm3

    add     r11, 8
    add     r9,  8
    jmp     .Ltail_loop\@

.Ltail_done\@:
    /* Next j */
    inc     rdi
    cmp     rdi, r8
    jle     .Lj_loop\@

    /* Next i */
    add     rax, r12
    add     rcx, r12
    inc     rsi
    cmp     rsi, r8
    jle     .Li_loop\@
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
    mov     rbx, rsi               /* n */
    mov     rbp, rdi               /* tsteps */
    mov     r14, rdx               /* A (src base for first pass) */
    mov     r15, rcx               /* B (dst base for first pass) */

    /* stride_i = n*n*8, stride_j = n*8 */
    mov     rax, rbx
    imul    rax, rbx
    shl     rax, 3
    mov     r12, rax               /* stride_i_bytes */
    lea     r13, [rbx*8]           /* stride_j_bytes */

    /* Load constants 0.125 and 0.25 into ymm0, ymm1 */
    vmovsd  xmm0, [const_0_125]
    vpbroadcastsd ymm0, xmm0
    vmovsd  xmm1, [const_0_25]
    vpbroadcastsd ymm1, xmm1

    /* Main time-step loop */
    test    rbp, rbp
    jz      .Ldone
.Ltsteps_loop:
    /* Pass 1: A -> B */
    HEAT_KERNEL
    /* Swap src and dst */
    xchg    r14, r15
    /* Pass 2: B -> A */
    HEAT_KERNEL
    /* Swap back to original */
    xchg    r14, r15

    dec     rbp
    jnz     .Ltsteps_loop

.Ldone:
    /* Restore callee-saved registers */
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

.size heat3d, .-heat3d


.section .rodata
.align 16
const_0_125:
    .double 0.125
const_0_25:
    .double 0.25
