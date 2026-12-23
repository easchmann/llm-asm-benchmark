/* mvt: x1[i] += sum_j A[i*n+j]*y_1[j] ;  x2[i] += sum_j A[j*n+i]*y_2[j]
 *
 * System V AMD64:
 *   rdi = n
 *   rsi = x1
 *   rdx = x2
 *   rcx = y_1
 *   r8  = y_2
 *   r9  = A
 *
 * AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        push    %r12
        push    %r13

        test    %rdi, %rdi
        jle     .Ldone

        mov     %rdi, %r12
        and     $-8, %r12               /* n8 = n & ~7 */
        mov     %rdi, %r13
        and     $-4, %r13               /* n4 = n & ~3 */

/* ---------------------------------------------------------------- */
/* Loop 1:  x1[i] += dot( A[i][*] , y_1[*] )                        */
/* ---------------------------------------------------------------- */
        xor     %r10, %r10              /* i = 0            */
        mov     %r9,  %r11              /* row ptr = A      */

        .p2align 4
.L1_row:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xor     %rax, %rax              /* j = 0 */

        .p2align 4
.L1_j8:
        cmp     %r12, %rax
        jae     .L1_j4
        vmovupd (%r11,%rax,8), %ymm2
        vmovupd 32(%r11,%rax,8), %ymm3
        vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
        vmulpd  32(%rcx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        add     $8, %rax
        jmp     .L1_j8

.L1_j4:
        cmp     %r13, %rax
        jae     .L1_red
        vmovupd (%r11,%rax,8), %ymm2
        vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        add     $4, %rax

.L1_red:
        vaddpd        %ymm1, %ymm0, %ymm0
        vextractf128  $1, %ymm0, %xmm1
        vaddpd        %xmm1, %xmm0, %xmm0
        vunpckhpd     %xmm0, %xmm0, %xmm1
        vaddsd        %xmm1, %xmm0, %xmm0

        .p2align 4
.L1_j1:
        cmp     %rdi, %rax
        jae     .L1_store
        vmovsd  (%r11,%rax,8), %xmm2
        vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        inc     %rax
        jmp     .L1_j1

.L1_store:
        vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%r10,8)

        lea     (%r11,%rdi,8), %r11     /* next row of A */
        inc     %r10
        cmp     %rdi, %r10
        jb      .L1_row

/* ---------------------------------------------------------------- */
/* Loop 2:  interchanged -> for j: for i: x2[i] += A[j*n+i]*y_2[j]  */
/* (same accumulation order per element as the reference code)      */
/* ---------------------------------------------------------------- */
        xor     %r10, %r10              /* j = 0       */
        mov     %r9,  %r11              /* row ptr = A */

        .p2align 4
.L2_row:
        vbroadcastsd (%r8,%r10,8), %ymm4        /* y_2[j] */
        xor     %rax, %rax                      /* i = 0  */

        .p2align 4
.L2_i8:
        cmp     %r12, %rax
        jae     .L2_i4
        vmovupd (%r11,%rax,8), %ymm0
        vmovupd 32(%r11,%rax,8), %ymm1
        vmulpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm1, %ymm1
        vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
        vaddpd  32(%rdx,%rax,8), %ymm1, %ymm1
        vmovupd %ymm0, (%rdx,%rax,8)
        vmovupd %ymm1, 32(%rdx,%rax,8)
        add     $8, %rax
        jmp     .L2_i8

.L2_i4:
        cmp     %r13, %rax
        jae     .L2_i1
        vmovupd (%r11,%rax,8), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%rax,8)
        add     $4, %rax

        .p2align 4
.L2_i1:
        cmp     %rdi, %rax
        jae     .L2_next
        vmovsd  (%r11,%rax,8), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%rax,8)
        inc     %rax
        jmp     .L2_i1

.L2_next:
        lea     (%r11,%rdi,8), %r11     /* next row of A */
        inc     %r10
        cmp     %rdi, %r10
        jb      .L2_row

.Ldone:
        vzeroupper
        pop     %r13
        pop     %r12
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
