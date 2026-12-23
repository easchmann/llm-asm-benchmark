/*
 * bicg - Bi-Conjugate Gradient kernel
 * void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
 *
 * Computes:
 *   s = A^T * r
 *   q = A * p
 * where A is an n x m matrix (row-major), s and p are length m, q and r are length n.
 *
 * Optimized with AVX2 (256-bit YMM registers, FMA).
 */

#include <linux/unistd.h>

.text
.globl bicg
.type bicg, @function
.align 16

bicg:
    .cfi_startproc

    /* Save callee-saved registers */
    push    %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    push    %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24
    push    %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -32
    push    %r14
    .cfi_def_cfa_offset 40
    .cfi_offset %r14, -40
    push    %r15
    .cfi_def_cfa_offset 48
    .cfi_offset %r15, -48

    /* Load arguments into registers */
    mov     %rdi, %r10          /* m */
    mov     %rsi, %r11          /* n */
    mov     %rdx, %r12          /* A_base */
    mov     %rcx, %r13          /* s_base */
    mov     %r8,  %r15          /* q_base */
    mov     %r9,  %r14          /* p_base */
    mov     48(%rsp), %rbx      /* r_base (7th argument, after 5 pushes) */

    /* Initialize s[0..m-1] = 0.0 using vector stores */
    vxorpd  %ymm0, %ymm0, %ymm0
    mov     %r13, %rdi          /* s_ptr = s_base */
    mov     %r10, %rax
    shl     $3, %rax            /* rax = m * 8 */
    add     %r13, %rax          /* rax = s_end */
1:
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    cmp     %rax, %rdi
    jb      1b

    /* Scalar cleanup for s initialization (m % 4) */
    mov     %r10, %rcx
    and     $3, %rcx            /* rcx = m % 4 */
    test    %rcx, %rcx
    jz      2f
    vxorpd  %xmm0, %xmm0, %xmm0
3:
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jnz     3b
2:

    /* Precompute constants */
    mov     %r10, %rax
    and     $3, %rax            /* rax = scalar_count = m % 4 (constant) */
    mov     %r12, %rdi          /* A_row_ptr = A_base */
    xor     %rsi, %rsi          /* i = 0 */

outer_loop:
    cmp     %r11, %rsi
    jge     end_outer

    /* Load r[i] and broadcast to YMM4 */
    vmovsd  (%rbx, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    /* Zero q accumulator (YMM0) */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Set up inner-loop pointers */
    mov     %r13, %rcx          /* s_ptr = s_base */
    mov     %r14, %r8           /* p_ptr = p_base */

    /* Vector loop counter (m / 4) */
    mov     %r10, %r9
    shr     $2, %r9             /* r9 = vec_count */
    test    %r9, %r9
    jz      scalar_loop_start

vector_loop:
    vmovupd (%rdi), %ymm1       /* load A chunk */
    vmovupd (%r8),  %ymm2       /* load p chunk */
    vmovupd (%rcx), %ymm3       /* load s chunk */

    vfmadd231pd %ymm1, %ymm2, %ymm0   /* q_acc += A * p */
    vfmadd231pd %ymm1, %ymm4, %ymm3   /* s_chunk += A * r_i */

    vmovupd %ymm3, (%rcx)               /* store s chunk */

    add     $32, %rdi
    add     $32, %r8
    add     $32, %rcx
    dec     %r9
    jnz     vector_loop

scalar_loop_start:
    mov     %rax, %r9             /* r9 = scalar_count */
    test    %r9, %r9
    jz      reduce_store

scalar_loop:
    vmovsd  (%rdi), %xmm1         /* load A element */
    vmovsd  (%r8),  %xmm2         /* load p element */
    vmovsd  (%rcx), %xmm3         /* load s element */

    vmulsd  %xmm2, %xmm1, %xmm5   /* xmm5 = A * p */
    vaddsd  %xmm5, %xmm0, %xmm0   /* accumulate q (low 64 bits of ymm0) */

    vmulsd  %xmm4, %xmm1, %xmm5   /* xmm5 = A * r_i */
    vaddsd  %xmm5, %xmm3, %xmm3   /* s += A * r_i */
    vmovsd  %xmm3, (%rcx)         /* store s element */

    add     $8, %rdi
    add     $8, %r8
    add     $8, %rcx
    dec     %r9
    jnz     scalar_loop

reduce_store:
    /* Horizontal sum of ymm0 (4 partial sums) -> scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15, %rsi, 8)    /* q[i] = sum */

    /* Next row: A_row_ptr already advanced by m*8 */
    inc     %rsi
    jmp     outer_loop

end_outer:
    /* Restore callee-saved registers */
    pop     %r15
    .cfi_def_cfa_offset 40
    pop     %r14
    .cfi_def_cfa_offset 32
    pop     %r13
    .cfi_def_cfa_offset 24
    pop     %r12
    .cfi_def_cfa_offset 16
    pop     %rbx
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc

.size bicg, .-bicg
