/* mm2: D = beta*D + (alpha*A*B)*C   -- call-id: 413535 */

        .text
        .globl  mm2
        .type   mm2, @function

/* Stack layout:
   On entry: 0(%rsp)=ret, 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D
   We push rbx,r12,r13,r14,r15 (5*8=40) then sub $64 for locals.
   Total displacement from entry rsp: 40+64 = 104.
   So incoming stack args are at 104+8=112(%rsp), 120(%rsp), 128(%rsp).

   Locals (rsp-relative, 0..63):
     0(%rsp)  alpha
     8(%rsp)  beta
    16(%rsp)  ni
    24(%rsp)  nj
    32(%rsp)  nk
    40(%rsp)  nl
    48(%rsp)  tmp
    56(%rsp)  A
*/

#define LALPHA   0(%rsp)
#define LBETA    8(%rsp)
#define LNI     16(%rsp)
#define LNJ     24(%rsp)
#define LNK     32(%rsp)
#define LNL     40(%rsp)
#define LTMP    48(%rsp)
#define LA      56(%rsp)

mm2:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $64, %rsp

        mov     112(%rsp), %r10         /* B */
        mov     120(%rsp), %r11         /* C */
        mov     128(%rsp), %rbx         /* D */

        vmovsd  %xmm0, LALPHA           /* alpha */
        vmovsd  %xmm1, LBETA            /* beta  */

        mov     %rdi, LNI               /* ni */
        mov     %rsi, LNJ               /* nj */
        mov     %rdx, LNK               /* nk */
        mov     %rcx, LNL               /* nl */
        mov     %r8,  LTMP              /* tmp */
        mov     %r9,  LA                /* A */

        /* ------------------------------------------------------------
           Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
           ------------------------------------------------------------ */

        vbroadcastsd LALPHA, %ymm15     /* alpha */

        xor     %r12, %r12              /* i = 0 */
.L1_i:
        cmp     LNI, %r12
        jge     .L1_done

        /* r13 = &tmp[i][0] = tmp + i*nj*8 */
        mov     %r12, %rax
        imul    LNJ, %rax
        shl     $3, %rax
        mov     LTMP, %r13
        add     %rax, %r13

        /* r14 = &A[i][0] = A + i*nk*8 */
        mov     %r12, %rax
        imul    LNK, %rax
        shl     $3, %rax
        mov     LA, %r14
        add     %rax, %r14

        /* zero the tmp row */
        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %rax, %rax              /* j */
        mov     LNJ, %rcx               /* nj */
        mov     %rcx, %rdx
        and     $-4, %rdx               /* nj & ~3 */
.L1_zero_v:
        cmp     %rdx, %rax
        jge     .L1_zero_vdone
        vmovupd %ymm0, (%r13,%rax,8)
        add     $4, %rax
        jmp     .L1_zero_v
.L1_zero_vdone:
        cmp     %rcx, %rax
        jge     .L1_zero_done
        vmovsd  %xmm0, (%r13,%rax,8)
        inc     %rax
        jmp     .L1_zero_vdone
.L1_zero_done:

        /* k loop over nk */
        xor     %r15, %r15              /* k = 0 */
.L1_k:
        cmp     LNK, %r15
        jge     .L1_k_done

        vbroadcastsd (%r14,%r15,8), %ymm14      /* A[i][k] */

        /* rdi = &B[k][0] = B + k*nj*8 */
        mov     %r15, %rax
        imul    LNJ, %rax
        shl     $3, %rax
        lea     (%r10,%rax), %rdi

        mov     LNJ, %rcx               /* nj */
        mov     %rcx, %rdx
        and     $-16, %rdx
        xor     %rax, %rax              /* j */

.L1_j16:
        cmp     %rdx, %rax
        jge     .L1_j16_done
        vmovupd (%rdi,%rax,8), %ymm0
        vmovupd 32(%rdi,%rax,8), %ymm1
        vmovupd 64(%rdi,%rax,8), %ymm2
        vmovupd 96(%rdi,%rax,8), %ymm3
        vmovupd (%r13,%rax,8), %ymm4
        vmovupd 32(%r13,%rax,8), %ymm5
        vmovupd 64(%r13,%rax,8), %ymm6
        vmovupd 96(%r13,%rax,8), %ymm7
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm14, %ymm2, %ymm2
        vmulpd  %ymm14, %ymm3, %ymm3
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm6, %ymm6
        vaddpd  %ymm3, %ymm7, %ymm7
        vmovupd %ymm4, (%r13,%rax,8)
        vmovupd %ymm5, 32(%r13,%rax,8)
        vmovupd %ymm6, 64(%r13,%rax,8)
        vmovupd %ymm7, 96(%r13,%rax,8)
        add     $16, %rax
        jmp     .L1_j16
.L1_j16_done:

        mov     %rcx, %rdx
        and     $-4, %rdx
.L1_j4:
        cmp     %rdx, %rax
        jge     .L1_j4_done
        vmovupd (%rdi,%rax,8), %ymm0
        vmovupd (%r13,%rax,8), %ymm4
        vmulpd  %ymm14, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        add     $4, %rax
        jmp     .L1_j4
.L1_j4_done:

.L1_j1:
        cmp     %rcx, %rax
        jge     .L1_j1_done
        vmovsd  (%rdi,%rax,8), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  (%r13,%rax,8), %xmm4
        vaddsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        inc     %rax
        jmp     .L1_j1
.L1_j1_done:

        inc     %r15
        jmp     .L1_k
.L1_k_done:

        /* scale tmp row by alpha */
        mov     LNJ, %rcx
        mov     %rcx, %rdx
        and     $-4, %rdx
        xor     %rax, %rax
.L1_sc4:
        cmp     %rdx, %rax
        jge     .L1_sc4_done
        vmovupd (%r13,%rax,8), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r13,%rax,8)
        add     $4, %rax
        jmp     .L1_sc4
.L1_sc4_done:
.L1_sc1:
        cmp     %rcx, %rax
        jge     .L1_sc1_done
        vmovsd  (%r13,%rax,8), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rax,8)
        inc     %rax
        jmp     .L1_sc1
.L1_sc1_done:

        inc     %r12
        jmp     .L1_i
.L1_done:

        /* ------------------------------------------------------------
           Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
           k over nj, j over nl
           ------------------------------------------------------------ */

        vbroadcastsd LBETA, %ymm15      /* beta */

        xor     %r12, %r12              /* i = 0 */
.L2_i:
        cmp     LNI, %r12
        jge     .L2_done

        /* r13 = &D[i][0] = D + i*nl*8 */
        mov     %r12, %rax
        imul    LNL, %rax
        shl     $3, %rax
        lea     (%rbx,%rax), %r13

        /* r14 = &tmp[i][0] = tmp + i*nj*8 */
        mov     %r12, %rax
        imul    LNJ, %rax
        shl     $3, %rax
        mov     LTMP, %r14
        add     %rax, %r14

        /* D row *= beta */
        mov     LNL, %rcx               /* nl */
        mov     %rcx, %rdx
        and     $-4, %rdx
        xor     %rax, %rax
.L2_b4:
        cmp     %rdx, %rax
        jge     .L2_b4_done
        vmovupd (%r13,%rax,8), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r13,%rax,8)
        add     $4, %rax
        jmp     .L2_b4
.L2_b4_done:
.L2_b1:
        cmp     %rcx, %rax
        jge     .L2_b1_done
        vmovsd  (%r13,%rax,8), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rax,8)
        inc     %rax
        jmp     .L2_b1
.L2_b1_done:

        /* k loop over nj */
        xor     %r15, %r15              /* k = 0 */
.L2_k:
        cmp     LNJ, %r15
        jge     .L2_k_done

        vbroadcastsd (%r14,%r15,8), %ymm14      /* tmp[i][k] */

        /* rdi = &C[k][0] = C + k*nl*8 */
        mov     %r15, %rax
        imul    LNL, %rax
        shl     $3, %rax
        lea     (%r11,%rax), %rdi

        mov     LNL, %rcx               /* nl */
        mov     %rcx, %rdx
        and     $-16, %rdx
        xor     %rax, %rax

.L2_j16:
        cmp     %rdx, %rax
        jge     .L2_j16_done
        vmovupd (%rdi,%rax,8), %ymm0
        vmovupd 32(%rdi,%rax,8), %ymm1
        vmovupd 64(%rdi,%rax,8), %ymm2
        vmovupd 96(%rdi,%rax,8), %ymm3
        vmovupd (%r13,%rax,8), %ymm4
        vmovupd 32(%r13,%rax,8), %ymm5
        vmovupd 64(%r13,%rax,8), %ymm6
        vmovupd 96(%r13,%rax,8), %ymm7
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm14, %ymm2, %ymm2
        vmulpd  %ymm14, %ymm3, %ymm3
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm2, %ymm6, %ymm6
        vaddpd  %ymm3, %ymm7, %ymm7
        vmovupd %ymm4, (%r13,%rax,8)
        vmovupd %ymm5, 32(%r13,%rax,8)
        vmovupd %ymm6, 64(%r13,%rax,8)
        vmovupd %ymm7, 96(%r13,%rax,8)
        add     $16, %rax
        jmp     .L2_j16
.L2_j16_done:

        mov     %rcx, %rdx
        and     $-4, %rdx
.L2_j4:
        cmp     %rdx, %rax
        jge     .L2_j4_done
        vmovupd (%rdi,%rax,8), %ymm0
        vmovupd (%r13,%rax,8), %ymm4
        vmulpd  %ymm14, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        add     $4, %rax
        jmp     .L2_j4
.L2_j4_done:

.L2_j1:
        cmp     %rcx, %rax
        jge     .L2_j1_done
        vmovsd  (%rdi,%rax,8), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  (%r13,%rax,8), %xmm4
        vaddsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        inc     %rax
        jmp     .L2_j1
.L2_j1_done:

        inc     %r15
        jmp     .L2_k
.L2_k_done:

        inc     %r12
        jmp     .L2_i
.L2_done:

        vzeroupper
        add     $64, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
