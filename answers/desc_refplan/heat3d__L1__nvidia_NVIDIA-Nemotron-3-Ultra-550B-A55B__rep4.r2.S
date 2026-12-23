.section .rodata
.align 32
const_0_125:
    .double 0.125, 0.125, 0.125, 0.125

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Prologue: save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* half-steps = 2 * tsteps */
    lea     (%rdi,%rdi), %rdi

    /* r15 = plane_stride = 8 * n * n */
    mov     %rsi, %r15
    imul    %rsi, %r15
    sal     $3, %r15

    /* r11 = vector_end_k = 1 + ((n-2) & -4) */
    mov     %rsi, %r11
    sub     $2, %r11
    and     $-4, %r11
    add     $1, %r11

    /* Load constants */
    vmovapd const_0_125(%rip), %ymm15   /* 0.125 broadcast for vector (also %xmm15 for scalar) */

.half_step_loop:
    /* i loop: i from 1 to n-2 */
    mov     $1, %r8
.i_loop:
    lea     -1(%rsi), %r10          /* r10 = n-1 */
    cmp     %r10, %r8
    jg      .end_i_loop

    /* j loop: j from 1 to n-2 */
    mov     $1, %r9
.j_loop:
    lea     -1(%rsi), %r10          /* r10 = n-1 */
    cmp     %r10, %r9
    jg      .end_j_loop

    /* Compute source line pointer: rax = source + 8*((i*n + j)*n) */
    mov     %r8, %rax
    imul    %rsi, %rax              /* i*n */
    add     %r9, %rax               /* i*n + j */
    imul    %rsi, %rax              /* (i*n + j)*n */
    sal     $3, %rax                /* *8 */
    add     %rdx, %rax              /* source line base */

    /* Compute destination line pointer: r12 = dest + same offset */
    mov     %r8, %r12
    imul    %rsi, %r12
    add     %r9, %r12
    imul    %rsi, %r12
    sal     $3, %r12
    add     %rcx, %r12

    /* Neighbor line pointers */
    lea     (%rax,%r15), %rbp       /* i+1 line */
    mov     %rax, %rbx
    sub     %r15, %rbx              /* i-1 line */

    /* row_stride = 8*n (in r10 temporarily) */
    lea     (,%rsi,8), %r10         /* r10 = 8*n */
    lea     (%rax,%r10), %r13       /* j+1 line */
    mov     %rax, %r14
    sub     %r10, %r14              /* j-1 line */

    /* Vectorized k loop: k = 1, 5, 9 ... while k < vector_end_k */
    mov     $1, %r10                /* k = 1 */
.vector_loop:
    cmp     %r11, %r10
    jge     .end_vector_loop

    /* Load center line: c_minus (k-1), c (k), c_plus (k+1) */
    vmovupd -8(%rax,%r10,8), %ymm0  /* c_minus */
    vmovupd (%rax,%r10,8), %ymm1    /* c */
    vmovupd 8(%rax,%r10,8), %ymm2   /* c_plus */

    /* 2*c in ymm3 */
    vaddpd  %ymm1, %ymm1, %ymm3     /* 2*c */

    /* d_k = c_plus + c_minus - 2*c */
    vaddpd  %ymm0, %ymm2, %ymm4     /* c_plus + c_minus */
    vsubpd  %ymm3, %ymm4, %ymm4     /* d_k */

    /* i dimension: i-1 and i+1 lines at k */
    vmovupd (%rbx,%r10,8), %ymm5    /* i-1 */
    vmovupd (%rbp,%r10,8), %ymm6    /* i+1 */
    vaddpd  %ymm6, %ymm5, %ymm5     /* i-1 + i+1 */
    vsubpd  %ymm3, %ymm5, %ymm5     /* d_i */

    /* j dimension: j-1 and j+1 lines at k */
    vmovupd (%r14,%r10,8), %ymm6    /* j-1 */
    vmovupd (%r13,%r10,8), %ymm7    /* j+1 */
    vaddpd  %ymm7, %ymm6, %ymm6     /* j-1 + j+1 */
    vsubpd  %ymm3, %ymm6, %ymm6     /* d_j */

    /* Multiply by 0.125 */
    vmulpd  %ymm15, %ymm4, %ymm4    /* 0.125 * d_k */
    vmulpd  %ymm15, %ymm5, %ymm5    /* 0.125 * d_i */
    vmulpd  %ymm15, %ymm6, %ymm6    /* 0.125 * d_j */

    /* Sum contributions and add center */
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm4, %ymm4     /* result = c + 0.125*(d_k+d_i+d_j) */

    /* Store to destination */
    vmovupd %ymm4, (%r12,%r10,8)

    add     $4, %r10                /* k += 4 */
    jmp     .vector_loop
.end_vector_loop:

    /* Scalar k loop: k from vector_end_k to n-2 */
    lea     -1(%rsi), %r11          /* r11 = n-1 */
.scalar_loop:
    cmp     %r11, %r10
    jge     .end_scalar_loop

    /* Load values */
    movsd   -8(%rax,%r10,8), %xmm0  /* c_minus */
    movsd   (%rax,%r10,8), %xmm1    /* c */
    movsd   8(%rax,%r10,8), %xmm2   /* c_plus */
    movsd   (%rbx,%r10,8), %xmm3    /* i-1 */
    movsd   (%rbp,%r10,8), %xmm4    /* i+1 */
    movsd   (%r14,%r10,8), %xmm5    /* j-1 */
    movsd   (%r13,%r10,8), %xmm6    /* j+1 */

    /* d_k = c_plus - 2*c + c_minus */
    addsd   %xmm0, %xmm2
    movsd   %xmm1, %xmm8            /* save c */
    addsd   %xmm1, %xmm1            /* 2*c */
    subsd   %xmm1, %xmm2            /* d_k */

    /* d_i = i+1 - 2*c + i-1 */
    addsd   %xmm4, %xmm3
    subsd   %xmm1, %xmm3            /* d_i */

    /* d_j = j+1 - 2*c + j-1 */
    addsd   %xmm6, %xmm5
    subsd   %xmm1, %xmm5            /* d_j */

    /* Multiply by 0.125 (from %xmm15) */
    mulsd   %xmm15, %xmm2
    mulsd   %xmm15, %xmm3
    mulsd   %xmm15, %xmm5

    /* Sum and add center */
    addsd   %xmm3, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm8, %xmm2

    /* Store */
    movsd   %xmm2, (%r12,%r10,8)

    inc     %r10                    /* k += 1 */
    jmp     .scalar_loop
.end_scalar_loop:

    /* Next j */
    inc     %r9
    jmp     .j_loop
.end_j_loop:

    /* Next i */
    inc     %r8
    jmp     .i_loop
.end_i_loop:

    /* Swap source and destination pointers */
    xchg    %rdx, %rcx

    /* Next half-step */
    dec     %rdi
    jnz     .half_step_loop

    /* Epilogue */
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size heat3d, .-heat3d
