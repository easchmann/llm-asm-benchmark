/* mvt: x1 += A*y_1 ; x2 += A^T*y_2
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * rdi = n
 * rsi = x1
 * rdx = x2
 * rcx = y_1
 * r8  = y_2
 * r9  = A
 *
 * Fused over i: for each row i we simultaneously
 *   accumulate  s  = sum_j A[i][j]*y_1[j]     -> x1[i] += s
 *   and update  x2[j] += A[i][j]*y_2[i]
 * so each row of A is read exactly once.
 */

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        .cfi_startproc
        push    %rbp
        .cfi_def_cfa_offset 16
        .cfi_offset 6, -16
        mov     %rsp, %rbp
        .cfi_def_cfa_register 6
        push    %rbx
        .cfi_offset 3, -24
        push    %r12
        .cfi_offset 12, -32
        push    %r13
        .cfi_offset 13, -40
        push    %r14
        .cfi_offset 14, -48
        push    %r15
        .cfi_offset 15, -56

        test    %rdi, %rdi
        jle     .Ldone                  /* n >= 1 per spec, but be safe */

        mov     %rdi, %r10              /* r10 = n */
        mov     %r9,  %r11              /* r11 = &A[i][0], advances by n*8 */
        xor     %rbx, %rbx              /* rbx = i */

        mov     %r10, %r15
        shl     $3, %r15                /* r15 = n*8  (row stride in bytes) */

        /* vector trip count: r13 = n & ~3 (number of j done 4-wide) */
        mov     %r10, %r13
        and     $-4, %r13

.Lrow:
        /* broadcast y_2[i] into ymm3 */
        vbroadcastsd    (%r8,%rbx,8), %ymm3

        vxorpd  %xmm0, %xmm0, %xmm0     /* ymm0 = dot accumulator 0 */
        vxorpd  %xmm1, %xmm1, %xmm1     /* ymm1 = dot accumulator 1 */

        xor     %rax, %rax              /* rax = j */

        /* ---- unrolled-by-2 vector body: 8 doubles per iteration ---- */
        mov     %r13, %r12
        and     $-8, %r12               /* r12 = n & ~7 */
        cmp     $0, %r12
        je      .Lv4_pre

.Lv8:
        vmovupd (%r11,%rax,8), %ymm4            /* A[i][j .. j+3] */
        vmovupd 32(%r11,%rax,8), %ymm5          /* A[i][j+4..j+7] */

        /* x1 part: s += A*y_1 */
        vmulpd  (%rcx,%rax,8), %ymm4, %ymm6
        vmulpd  32(%rcx,%rax,8), %ymm5, %ymm7
        vaddpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm1, %ymm1

        /* x2 part: x2[j] += A*y_2[i] */
        vmovupd (%rdx,%rax,8), %ymm6
        vmovupd 32(%rdx,%rax,8), %ymm7
        vmulpd  %ymm3, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm7, %ymm7
        vmovupd %ymm6, (%rdx,%rax,8)
        vmovupd %ymm7, 32(%rdx,%rax,8)

        add     $8, %rax
        cmp     %r12, %rax
        jb      .Lv8

.Lv4_pre:
        cmp     %r13, %rax
        jae     .Lvec_end

.Lv4:
        vmovupd (%r11,%rax,8), %ymm4
        vmulpd  (%rcx,%rax,8), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0

        vmovupd (%rdx,%rax,8), %ymm7
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm7, %ymm7
        vmovupd %ymm7, (%rdx,%rax,8)

        add     $4, %rax
        cmp     %r13, %rax
        jb      .Lv4

.Lvec_end:
        /* horizontal reduce ymm0 + ymm1 -> xmm0 (scalar) */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128    $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* ---- scalar tail over remaining j ---- */
        cmp     %r10, %rax
        jae     .Ltail_end

.Ltail:
        vmovsd  (%r11,%rax,8), %xmm4            /* a = A[i][j] */
        vmovsd  (%rcx,%rax,8), %xmm5            /* y_1[j] */
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0             /* s += a*y_1[j] */

        vmulsd  %xmm3, %xmm4, %xmm4             /* a*y_2[i] */
        vaddsd  (%rdx,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rdx,%rax,8)

        inc     %rax
        cmp     %r10, %rax
        jb      .Ltail

.Ltail_end:
        /* x1[i] += s */
        vaddsd  (%rsi,%rbx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rbx,8)

        add     %r15, %r11                      /* next row of A */
        inc     %rbx
        cmp     %r10, %rbx
        jb      .Lrow

        vzeroupper
.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        .cfi_def_cfa 7, 8
        ret
        .cfi_endproc
        .size   mvt, .-mvt

        .section        .note.GNU-stack,"",@progbits
