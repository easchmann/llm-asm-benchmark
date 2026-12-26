/* void bicg(long m, long n, const double *A, double *s, double *q,
            const double *p, const double *r)

   Computes:
     s[0..m-1] = 0
     for i in 0..n-1:
        q[i] = sum_j A[i*m+j] * p[j]
        s[j] += r[i] * A[i*m+j]   (for all j)

   GNU assembler, AT&T syntax, System V AMD64 ABI.
   Uses AVX / AVX2 (FMA) instructions. No calls.

   Register usage:
     rbx = m                  r12 = current row base (A)
     r13 = p base             r14 = s base
     r15 = q cursor (advances) rbp = r cursor (advances)
     rsi = row counter (n .. 1)
     rax = element counter, r10/r11 = cursors
     ymm0 = zero, ymm1 = q vector accumulator, ymm2/ymm3/ymm6 = temps
     (xmm6 = scalar tail accumulator; note VEX-128 ops zero the upper
      128 bits of their YMM destination, so the tail must not write to
      ymm1 or the reduction would lose lanes 2 and 3)
     ymm4 = broadcast r[i], ymm5 = temp                */

    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments */
    movq    %rdi, %rbx          /* m */
    movq    %rsi, %rsi          /* n (loop counter) */
    movq    %rdx, %r12          /* A row base */
    movq    %rcx, %r14          /* s base */
    movq    %r8,  %r15          /* q cursor */
    movq    %r9,  %r13          /* p base */
    movq    56(%rsp), %rbp      /* r (7th arg: 8(%rsp) at entry + 6 pushes) */

    /* -------------------- zero s -------------------- */
    vxorpd  %xmm0, %xmm0, %xmm0     /* zeroes the full ymm0 */
    movq    %r14, %r10
    movq    %rbx, %rax
.Lzero32:
    cmpq    $4, %rax
    jb      .Lzero_tail
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    subq    $4, %rax
    jmp     .Lzero32
.Lzero_tail:
    testq   %rax, %rax
    jz      .Lzero_done
.Lzero1:
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    decq    %rax
    jnz     .Lzero1
.Lzero_done:

    /* -------------------- main row loop -------------------- */
.Lrow_loop:
    /* ---- q[i] = dot(row_i, p) ---- */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %xmm6, %xmm6, %xmm6    /* scalar tail accumulator */
    movq    %r12, %r10          /* row cursor */
    movq    %r13, %r11          /* p cursor */
    movq    %rbx, %rax          /* j = m */
.Lq4:
    cmpq    $4, %rax
    jb      .Lqtail
    vmovupd (%r10), %ymm2
    vmovupd (%r11), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm1     /* acc += A*p */
    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rax
    jmp     .Lq4
.Lqtail:
    testq   %rax, %rax
    jz      .Lqsum
.Lq1:
    vmovsd  (%r10), %xmm2
    vmulsd  (%r11), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6         /* accumulate tail separately */
    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .Lq1
.Lqsum:
    /* horizontal reduction of ymm1 (+ xmm6 tail) */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1     /* [d0+d2, d1+d3] */
    vpermilpd $1, %xmm1, %xmm2      /* [d1+d3, d0+d2] */
    vaddsd  %xmm2, %xmm1, %xmm1     /* d0+d1+d2+d3 */
    vaddsd  %xmm6, %xmm1, %xmm1     /* plus scalar tail */
    vmovsd  %xmm1, (%r15)
    addq    $8, %r15

    /* ---- broadcast r[i] ---- */
    vbroadcastsd (%rbp), %ymm4
    addq    $8, %rbp

    /* ---- s[j] += r[i] * A[i][j] ---- */
    movq    %r14, %r10          /* s cursor */
    movq    %r12, %r11          /* row cursor */
    movq    %rbx, %rax          /* j = m */
.Ls4:
    cmpq    $4, %rax
    jb      .Lstail
    vmovupd (%r10), %ymm5
    vmovupd (%r11), %ymm6
    vfmadd231pd %ymm6, %ymm4, %ymm5     /* s += A * r_i */
    vmovupd %ymm5, (%r10)
    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rax
    jmp     .Ls4
.Lstail:
    testq   %rax, %rax
    jz      .Lsdone
.Ls1:
    vmovsd  (%r10), %xmm5
    vfmadd231sd (%r11), %xmm4, %xmm5    /* s += A * r_i */
    vmovsd  %xmm5, (%r10)
    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .Ls1
.Lsdone:
    /* advance to next row of A */
    leaq    (%r12,%rbx,8), %r12
    decq    %rsi
    jnz     .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
