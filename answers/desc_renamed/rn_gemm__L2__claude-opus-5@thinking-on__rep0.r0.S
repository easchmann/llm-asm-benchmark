/* P = s*U*V + t*P
 *
 * void blend_product(double *P, const double *U, double s, const double *V,
 *                    long rows, double t, long cols, long inner)
 *
 * rdi = P, rsi = U, xmm0 = s, rdx = V, rcx = rows, xmm1 = t,
 * r8 = cols, r9 = inner
 *
 * All matrices column major:  A(i,j) = A[j*nrows + i]
 *
 * Strategy: register-blocked micro kernels.
 *   - 4 columns x 8 rows  (8 accumulators)
 *   - 4 columns x 4 rows
 *   - 4 columns x 1 row
 *   - 1 column  x {8,4,1} rows   for the leftover columns
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

    .text
    .globl blend_product
    .type  blend_product, @function
blend_product:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $48, %rsp

    vmovsd %xmm0, (%rsp)            /* s */
    vmovsd %xmm1, 8(%rsp)           /* t */

    mov %rdx, %r11                  /* r11 = V column-block base   */
    mov %rdi, %r10                  /* r10 = P column-block base   */
    mov %rcx, %r13
    shl $3, %r13                    /* r13 = rows*8                */
    lea (%r13,%r13,2), %rbp         /* rbp = 3*rows*8              */
    mov %r9, %r15
    shl $3, %r15                    /* r15 = inner*8               */
    lea (%r15,%r15,2), %r14         /* r14 = 3*inner*8             */

/* registers used throughout:
 *   rsi = U base, rcx = rows, r9 = inner, r8 = remaining columns
 *   rbx = current row index i, rdx = k counter
 *   rdi = V walking pointer / scratch, r12 = U walking pointer
 *   rax = scratch
 */

    cmp $4, %r8
    jl  .Lcol1_loop

/* =====================================================================
 *  blocks of 4 columns
 * ===================================================================== */
.Lcol4_loop:
    xor %rbx, %rbx

/* ---------------- 4 columns x 8 rows ---------------- */
.LA8:
    lea 8(%rbx), %rax
    cmp %rcx, %rax
    jg  .LA4

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7

    lea (%rsi,%rbx,8), %r12         /* &U(i,0) */
    mov %r11, %rdi                  /* &V(0,j) */
    mov %r9, %rdx
.LA8k:
    vmovupd (%r12), %ymm12
    vmovupd 32(%r12), %ymm13
    vbroadcastsd (%rdi), %ymm8
    vbroadcastsd (%rdi,%r15,1), %ymm9
    vbroadcastsd (%rdi,%r15,2), %ymm10
    vbroadcastsd (%rdi,%r14,1), %ymm11

    vmulpd %ymm12, %ymm8, %ymm14
    vaddpd %ymm14, %ymm0, %ymm0
    vmulpd %ymm13, %ymm8, %ymm15
    vaddpd %ymm15, %ymm1, %ymm1

    vmulpd %ymm12, %ymm9, %ymm14
    vaddpd %ymm14, %ymm2, %ymm2
    vmulpd %ymm13, %ymm9, %ymm15
    vaddpd %ymm15, %ymm3, %ymm3

    vmulpd %ymm12, %ymm10, %ymm14
    vaddpd %ymm14, %ymm4, %ymm4
    vmulpd %ymm13, %ymm10, %ymm15
    vaddpd %ymm15, %ymm5, %ymm5

    vmulpd %ymm12, %ymm11, %ymm14
    vaddpd %ymm14, %ymm6, %ymm6
    vmulpd %ymm13, %ymm11, %ymm15
    vaddpd %ymm15, %ymm7, %ymm7

    add $8, %rdi
    add %r13, %r12
    dec %rdx
    jnz .LA8k

    vbroadcastsd (%rsp), %ymm8      /* s */
    vbroadcastsd 8(%rsp), %ymm9     /* t */
    lea (%r10,%rbx,8), %rax         /* &P(i,j) */

    vmulpd %ymm8, %ymm0, %ymm0
    vmulpd %ymm8, %ymm1, %ymm1
    vmulpd (%rax), %ymm9, %ymm14
    vmulpd 32(%rax), %ymm9, %ymm15
    vaddpd %ymm14, %ymm0, %ymm0
    vaddpd %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)

    lea (%rax,%r13,1), %rdi
    vmulpd %ymm8, %ymm2, %ymm2
    vmulpd %ymm8, %ymm3, %ymm3
    vmulpd (%rdi), %ymm9, %ymm14
    vmulpd 32(%rdi), %ymm9, %ymm15
    vaddpd %ymm14, %ymm2, %ymm2
    vaddpd %ymm15, %ymm3, %ymm3
    vmovupd %ymm2, (%rdi)
    vmovupd %ymm3, 32(%rdi)

    lea (%rax,%r13,2), %rdi
    vmulpd %ymm8, %ymm4, %ymm4
    vmulpd %ymm8, %ymm5, %ymm5
    vmulpd (%rdi), %ymm9, %ymm14
    vmulpd 32(%rdi), %ymm9, %ymm15
    vaddpd %ymm14, %ymm4, %ymm4
    vaddpd %ymm15, %ymm5, %ymm5
    vmovupd %ymm4, (%rdi)
    vmovupd %ymm5, 32(%rdi)

    lea (%rax,%rbp,1), %rdi
    vmulpd %ymm8, %ymm6, %ymm6
    vmulpd %ymm8, %ymm7, %ymm7
    vmulpd (%rdi), %ymm9, %ymm14
    vmulpd 32(%rdi), %ymm9, %ymm15
    vaddpd %ymm14, %ymm6, %ymm6
    vaddpd %ymm15, %ymm7, %ymm7
    vmovupd %ymm6, (%rdi)
    vmovupd %ymm7, 32(%rdi)

    add $8, %rbx
    jmp .LA8

/* ---------------- 4 columns x 4 rows ---------------- */
.LA4:
    lea 4(%rbx), %rax
    cmp %rcx, %rax
    jg  .LA1

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    lea (%rsi,%rbx,8), %r12
    mov %r11, %rdi
    mov %r9, %rdx
.LA4k:
    vmovupd (%r12), %ymm12
    vbroadcastsd (%rdi), %ymm8
    vbroadcastsd (%rdi,%r15,1), %ymm9
    vbroadcastsd (%rdi,%r15,2), %ymm10
    vbroadcastsd (%rdi,%r14,1), %ymm11

    vmulpd %ymm12, %ymm8, %ymm14
    vaddpd %ymm14, %ymm0, %ymm0
    vmulpd %ymm12, %ymm9, %ymm15
    vaddpd %ymm15, %ymm1, %ymm1
    vmulpd %ymm12, %ymm10, %ymm14
    vaddpd %ymm14, %ymm2, %ymm2
    vmulpd %ymm12, %ymm11, %ymm15
    vaddpd %ymm15, %ymm3, %ymm3

    add $8, %rdi
    add %r13, %r12
    dec %rdx
    jnz .LA4k

    vbroadcastsd (%rsp), %ymm8
    vbroadcastsd 8(%rsp), %ymm9
    lea (%r10,%rbx,8), %rax

    vmulpd %ymm8, %ymm0, %ymm0
    vmulpd (%rax), %ymm9, %ymm14
    vaddpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)

    lea (%rax,%r13,1), %rdi
    vmulpd %ymm8, %ymm1, %ymm1
    vmulpd (%rdi), %ymm9, %ymm14
    vaddpd %ymm14, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)

    lea (%rax,%r13,2), %rdi
    vmulpd %ymm8, %ymm2, %ymm2
    vmulpd (%rdi), %ymm9, %ymm14
    vaddpd %ymm14, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)

    lea (%rax,%rbp,1), %rdi
    vmulpd %ymm8, %ymm3, %ymm3
    vmulpd (%rdi), %ymm9, %ymm14
    vaddpd %ymm14, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)

    add $4, %rbx
    jmp .LA4

/* ---------------- 4 columns x 1 row ---------------- */
.LA1:
    cmp %rcx, %rbx
    jge .LAdone

    vxorpd %xmm0, %xmm0, %xmm0
    vxorpd %xmm1, %xmm1, %xmm1
    vxorpd %xmm2, %xmm2, %xmm2
    vxorpd %xmm3, %xmm3, %xmm3

    lea (%rsi,%rbx,8), %r12
    mov %r11, %rdi
    mov %r9, %rdx
.LA1k:
    vmovsd (%r12), %xmm12
    vmovsd (%rdi), %xmm8
    vmovsd (%rdi,%r15,1), %xmm9
    vmovsd (%rdi,%r15,2), %xmm10
    vmovsd (%rdi,%r14,1), %xmm11

    vmulsd %xmm12, %xmm8, %xmm8
    vaddsd %xmm8, %xmm0, %xmm0
    vmulsd %xmm12, %xmm9, %xmm9
    vaddsd %xmm9, %xmm1, %xmm1
    vmulsd %xmm12, %xmm10, %xmm10
    vaddsd %xmm10, %xmm2, %xmm2
    vmulsd %xmm12, %xmm11, %xmm11
    vaddsd %xmm11, %xmm3, %xmm3

    add $8, %rdi
    add %r13, %r12
    dec %rdx
    jnz .LA1k

    vmovsd (%rsp), %xmm8
    vmovsd 8(%rsp), %xmm9
    lea (%r10,%rbx,8), %rax

    vmulsd %xmm8, %xmm0, %xmm0
    vmulsd (%rax), %xmm9, %xmm14
    vaddsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%rax)

    lea (%rax,%r13,1), %rdi
    vmulsd %xmm8, %xmm1, %xmm1
    vmulsd (%rdi), %xmm9, %xmm14
    vaddsd %xmm14, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)

    lea (%rax,%r13,2), %rdi
    vmulsd %xmm8, %xmm2, %xmm2
    vmulsd (%rdi), %xmm9, %xmm14
    vaddsd %xmm14, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi)

    lea (%rax,%rbp,1), %rdi
    vmulsd %xmm8, %xmm3, %xmm3
    vmulsd (%rdi), %xmm9, %xmm14
    vaddsd %xmm14, %xmm3, %xmm3
    vmovsd %xmm3, (%rdi)

    inc %rbx
    jmp .LA1

.LAdone:
    lea (%r10,%r13,4), %r10         /* P += 4 columns */
    lea (%r11,%r15,4), %r11         /* V += 4 columns */
    sub $4, %r8
    cmp $4, %r8
    jge .Lcol4_loop

/* =====================================================================
 *  remaining columns, one at a time
 * ===================================================================== */
.Lcol1_loop:
    test %r8, %r8
    jle  .Ldone
    xor  %rbx, %rbx

/* ---------------- 1 column x 8 rows ---------------- */
.LB8:
    lea 8(%rbx), %rax
    cmp %rcx, %rax
    jg  .LB4

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    lea (%rsi,%rbx,8), %r12
    mov %r11, %rdi
    mov %r9, %rdx
.LB8k:
    vbroadcastsd (%rdi), %ymm8
    vmulpd (%r12), %ymm8, %ymm14
    vaddpd %ymm14, %ymm0, %ymm0
    vmulpd 32(%r12), %ymm8, %ymm15
    vaddpd %ymm15, %ymm1, %ymm1
    add $8, %rdi
    add %r13, %r12
    dec %rdx
    jnz .LB8k

    vbroadcastsd (%rsp), %ymm8
    vbroadcastsd 8(%rsp), %ymm9
    lea (%r10,%rbx,8), %rax
    vmulpd %ymm8, %ymm0, %ymm0
    vmulpd %ymm8, %ymm1, %ymm1
    vmulpd (%rax), %ymm9, %ymm14
    vmulpd 32(%rax), %ymm9, %ymm15
    vaddpd %ymm14, %ymm0, %ymm0
    vaddpd %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%rax)
    vmovupd %ymm1, 32(%rax)

    add $8, %rbx
    jmp .LB8

/* ---------------- 1 column x 4 rows ---------------- */
.LB4:
    lea 4(%rbx), %rax
    cmp %rcx, %rax
    jg  .LB1

    vxorpd %ymm0, %ymm0, %ymm0
    lea (%rsi,%rbx,8), %r12
    mov %r11, %rdi
    mov %r9, %rdx
.LB4k:
    vbroadcastsd (%rdi), %ymm8
    vmulpd (%r12), %ymm8, %ymm14
    vaddpd %ymm14, %ymm0, %ymm0
    add $8, %rdi
    add %r13, %r12
    dec %rdx
    jnz .LB4k

    vbroadcastsd (%rsp), %ymm8
    vbroadcastsd 8(%rsp), %ymm9
    lea (%r10,%rbx,8), %rax
    vmulpd %ymm8, %ymm0, %ymm0
    vmulpd (%rax), %ymm9, %ymm14
    vaddpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)

    add $4, %rbx
    jmp .LB4

/* ---------------- 1 column x 1 row ---------------- */
.LB1:
    cmp %rcx, %rbx
    jge .LBdone

    vxorpd %xmm0, %xmm0, %xmm0
    lea (%rsi,%rbx,8), %r12
    mov %r11, %rdi
    mov %r9, %rdx
.LB1k:
    vmovsd (%rdi), %xmm8
    vmulsd (%r12), %xmm8, %xmm8
    vaddsd %xmm8, %xmm0, %xmm0
    add $8, %rdi
    add %r13, %r12
    dec %rdx
    jnz .LB1k

    vmovsd (%rsp), %xmm8
    vmovsd 8(%rsp), %xmm9
    lea (%r10,%rbx,8), %rax
    vmulsd %xmm8, %xmm0, %xmm0
    vmulsd (%rax), %xmm9, %xmm14
    vaddsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%rax)

    inc %rbx
    jmp .LB1

.LBdone:
    add %r13, %r10                  /* P += 1 column */
    add %r15, %r11                  /* V += 1 column */
    dec %r8
    jmp .Lcol1_loop

.Ldone:
    vzeroupper
    add  $48, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size blend_product, .-blend_product
    .section .note.GNU-stack,"",@progbits
