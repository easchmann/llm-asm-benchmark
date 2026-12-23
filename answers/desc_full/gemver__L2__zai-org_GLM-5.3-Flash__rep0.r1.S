/* gemver - x86-64 GNU assembler, AT&T syntax, System V AMD64 ABI.
 *
 * Computes, in order:
 *   1) A = A + u1 v1^T + u2 v2^T
 *   2) x = x + beta * A^T * y + z      (uses updated A)
 *   3) w = w + alpha * A * x           (uses A from step 1 and x from step 2)
 *
 * ABI transmission:
 *   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
 *   r8 = u2, r9 = v2, stack args (after return address + 5 pushes): w, x, y, z.
 *
 * Uses AVX plus the AVX2 register-form vbroadcastsd. No AVX-512, no calls.
 * All AVX 3-operand ops keep any memory operand in the first (src2) slot,
 * which is where a memory operand is encodable for these instructions.
 */

        .text
        .globl  gemver
        .p2align 4
gemver:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* Stack-passed pointers: return address + 5 pushes = 48 bytes */
        mov     48(%rsp), %r15          /* r15 = w */
        mov     56(%rsp), %r14          /* r14 = x */
        mov     64(%rsp), %r13          /* r13 = y */
        mov     72(%rsp), %r12          /* r12 = z (reload before use below) */

        vmovapd %xmm0, %xmm2            /* xmm2 = alpha (saved) */
        vmovapd %xmm1, %xmm3            /* xmm3 = beta */

        mov     %rdi, %r10              /* r10 = n */
        mov     %r10, %r11
        shl     $3, %r11                /* r11 = n*8 : row stride of A in bytes */

/* ------------------------------------------------------------------ */
/* Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]                        */
/* ------------------------------------------------------------------ */
        mov     %rsi, %rdi              /* rdi -> current row of A */
        mov     %r10, %r12
        and     $-4, %r12               /* r12 = n & ~3 (vector limit) */
        xor     %ebx, %ebx              /* i = 0 */

.Ls1_row:
        vbroadcastsd (%rdx,%rbx,8), %ymm0      /* ymm0 = u1[i] */
        vbroadcastsd (%r8,%rbx,8),  %ymm1      /* ymm1 = u2[i] */
        xor     %eax, %eax              /* j = 0 */

.Ls1_v:
        cmp     %r12, %rax
        jae     .Ls1_t
        vmovupd (%rcx,%rax,8), %ymm5
        vmulpd  %ymm0, %ymm5, %ymm5            /* u1[i]*v1[j..j+3] */
        vmovupd (%r9,%rax,8),  %ymm6
        vmulpd  %ymm1, %ymm6, %ymm6            /* u2[i]*v2[j..j+3] */
        vaddpd  %ymm6, %ymm5, %ymm5
        vaddpd  (%rdi,%rax,8), %ymm5, %ymm5    /* += A[i][j..j+3] */
        vmovupd %ymm5, (%rdi,%rax,8)
        add     $4, %rax
        jmp     .Ls1_v

.Ls1_t:
        cmp     %r10, %rax
        jae     .Ls1_next
        vmovsd  (%rcx,%rax,8), %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5            /* u1[i]*v1[j] */
        vmovsd  (%r9,%rax,8),  %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6            /* u2[i]*v2[j] */
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  (%rdi,%rax,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%rdi,%rax,8)
        inc     %rax
        jmp     .Ls1_t

.Ls1_next:
        add     %r11, %rdi
        inc     %rbx
        cmp     %r10, %rbx
        jb      .Ls1_row

/* ------------------------------------------------------------------ */
/* Step 2a: x = x + z                                                  */
/* ------------------------------------------------------------------ */
        mov     72(%rsp), %r12          /* reload z pointer (r12 was reused) */
        mov     %r10, %r9
        and     $-4, %r9                /* r9 = n & ~3 (vector limit) */
        xor     %eax, %eax

.Lxz_v:
        cmp     %r9, %rax
        jae     .Lxz_t
        vmovupd (%r14,%rax,8), %ymm4
        vaddpd  (%r12,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rax,8)
        add     $4, %rax
        jmp     .Lxz_v

.Lxz_t:
        cmp     %r10, %rax
        jae     .Lxz_done
        vmovsd  (%r14,%rax,8), %xmm5
        vaddsd  (%r12,%rax,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%r14,%rax,8)
        inc     %rax
        jmp     .Lxz_t

.Lxz_done:

/* ------------------------------------------------------------------ */
/* Step 2b: x = x + beta * (A^T y).  Column-wise sum rewritten as a    */
/* row-wise accumulation:  x = x + sum_j (beta*y[j]) * A[j][:].        */
/* ------------------------------------------------------------------ */
        mov     %rsi, %rdi              /* rdi -> current row of A */
        xor     %ecx, %ecx              /* j = 0 */

.Ls2_row:
        vmulsd  (%r13,%rcx,8), %xmm3, %xmm0    /* xmm0 = beta * y[j] */
        vbroadcastsd %xmm0, %ymm0              /* broadcast (AVX2 form) */
        xor     %eax, %eax              /* k = 0 */

.Ls2_v:
        cmp     %r9, %rax
        jae     .Ls2_t
        vmulpd  (%rdi,%rax,8), %ymm0, %ymm4    /* s * A[j][k..k+3] */
        vaddpd  (%r14,%rax,8), %ymm4, %ymm4    /* += x[k..k+3] */
        vmovupd %ymm4, (%r14,%rax,8)
        add     $4, %rax
        jmp     .Ls2_v

.Ls2_t:
        cmp     %r10, %rax
        jae     .Ls2_next
        vmulsd  (%rdi,%rax,8), %xmm0, %xmm4
        vaddsd  (%r14,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        inc     %rax
        jmp     .Ls2_t

.Ls2_next:
        add     %r11, %rdi
        inc     %rcx
        cmp     %r10, %rcx
        jb      .Ls2_row

/* ------------------------------------------------------------------ */
/* Step 3: w = w + alpha * (A x), row-wise dot products.               */
/* ------------------------------------------------------------------ */
        mov     %rsi, %rdi              /* rdi -> current row of A */
        xor     %ebx, %ebx              /* i = 0 */

.Ls3_row:
        vxorpd  %ymm4, %ymm4, %ymm4     /* vector dot accumulator */
        vxorpd  %xmm7, %xmm7, %xmm7     /* scalar tail accumulator */
        xor     %eax, %eax              /* j = 0 */

.Ls3_v:
        cmp     %r9, %rax
        jae     .Ls3_t
        vmovupd (%rdi,%rax,8), %ymm5
        vmulpd  (%r14,%rax,8), %ymm5, %ymm5    /* A[i][j..]*x[j..] */
        vaddpd  %ymm5, %ymm4, %ymm4
        add     $4, %rax
        jmp     .Ls3_v

.Ls3_t:
        cmp     %r10, %rax
        jae     .Ls3_dot
        vmovsd  (%rdi,%rax,8), %xmm5
        vmulsd  (%r14,%rax,8), %xmm5, %xmm5    /* A[i][j]*x[j] */
        vaddsd  %xmm5, %xmm7, %xmm7
        inc     %rax
        jmp     .Ls3_t

.Ls3_dot:
        /* horizontal reduction of 4-lane accumulator */
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm4, %xmm5, %xmm5            /* pairwise add */
        vpermilpd $1, %xmm5, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5            /* complete sum in lane 0 */
        vaddsd  %xmm7, %xmm5, %xmm5            /* add scalar tail */
        vmulsd  %xmm2, %xmm5, %xmm5            /* *= alpha */
        vaddsd  (%r15,%rbx,8), %xmm5, %xmm5    /* += w[i] */
        vmovsd  %xmm5, (%r15,%rbx,8)

        add     %r11, %rdi
        inc     %rbx
        cmp     %r10, %rbx
        jb      .Ls3_row

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .section .note.GNU-stack,"",@progbits
