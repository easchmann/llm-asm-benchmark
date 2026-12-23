/* mm2: D = beta*D + (alpha*A*B)*C   -- call-id: 523293 */

        .text
        .globl  mm2
        .type   mm2, @function

/* register plan (after prologue):
   rdi = ni
   rsi = nj
   rdx = nk
   rcx = nl
   xmm0 = alpha  -> saved to stack slot
   xmm1 = beta   -> saved to stack slot
   r8  = tmp
   r9  = A
   r10 = B
   r11 = C
   rbx = D
*/

mm2:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $64, %rsp

        /* incoming stack args: at entry rsp+8 = B, +16 = C, +24 = D
           after push rbp (8) + 5 pushes (40) + sub 64 => offsets shift,
           use rbp-relative: rbp+16 = B, rbp+24 = C, rbp+32 = D */
        mov     16(%rbp), %r10          /* B */
        mov     24(%rbp), %r11          /* C */
        mov     32(%rbp), %rbx          /* D */

        vmovsd  %xmm0, -8(%rbp)         /* alpha */
        vmovsd  %xmm1, -16(%rbp)        /* beta  */

        /* save sizes in callee-saved / stack */
        mov     %rdi, -24(%rbp)         /* ni */
        mov     %rsi, -32(%rbp)         /* nj */
        mov     %rdx, -40(%rbp)         /* nk */
        mov     %rcx, -48(%rbp)         /* nl */
        mov     %r8,  -56(%rbp)         /* tmp */
        mov     %r9,  -64(%rbp)         /* A */

        /* ------------------------------------------------------------
           Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
           ------------------------------------------------------------ */

        /* broadcast alpha into ymm15 */
        vbroadcastsd -8(%rbp), %ymm15

        xor     %r12, %r12              /* i = 0 */
.L1_i:
        cmp     -24(%rbp), %r12
        jge     .L1_done

        /* trow = tmp + i*nj*8 */
        mov     %r12, %rax
        imul    -32(%rbp), %rax
        shl     $3, %rax
        mov     -56(%rbp), %r13
        add     %rax, %r13              /* r13 = &tmp[i][0] */

        /* arow = A + i*nk*8 */
        mov     %r12, %rax
        imul    -40(%rbp), %rax
        shl     $3, %rax
        mov     -64(%rbp), %r14
        add     %rax, %r14              /* r14 = &A[i][0] */

        /* zero the tmp row: j = 0..nj-1 */
        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %rax, %rax              /* j */
        mov     -32(%rbp), %rcx         /* nj */
        mov     %rcx, %rdx
        and     $-4, %rdx               /* nj4 = nj & ~3 */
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

        /* k loop */
        xor     %r15, %r15              /* k = 0 */
.L1_k:
        cmp     -40(%rbp), %r15
        jge     .L1_k_done

        /* a = A[i][k] broadcast */
        vbroadcastsd (%r14,%r15,8), %ymm14

        /* brow = B + k*nj*8 */
        mov     %r15, %rax
        imul    -32(%rbp), %rax
        shl     $3, %rax
        lea     (%r10,%rax), %rdi       /* rdi = &B[k][0] */

        mov     -32(%rbp), %rcx         /* nj */
        mov     %rcx, %rdx
        and     $-16, %rdx              /* nj16 */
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
        and     $-4, %rdx               /* nj4 */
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
        mov     -32(%rbp), %rcx         /* nj */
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
           k runs over nj, j over nl
           ------------------------------------------------------------ */

        vbroadcastsd -16(%rbp), %ymm15  /* beta */

        xor     %r12, %r12              /* i = 0 */
.L2_i:
        cmp     -24(%rbp), %r12
        jge     .L2_done

        /* drow = D + i*nl*8 */
        mov     %r12, %rax
        imul    -48(%rbp), %rax
        shl     $3, %rax
        lea     (%rbx,%rax), %r13       /* r13 = &D[i][0] */

        /* trow = tmp + i*nj*8 */
        mov     %r12, %rax
        imul    -32(%rbp), %rax
        shl     $3, %rax
        mov     -56(%rbp), %r14
        add     %rax, %r14              /* r14 = &tmp[i][0] */

        /* D row *= beta */
        mov     -48(%rbp), %rcx         /* nl */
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
        cmp     -32(%rbp), %r15
        jge     .L2_k_done

        vbroadcastsd (%r14,%r15,8), %ymm14      /* tmp[i][k] */

        /* crow = C + k*nl*8 */
        mov     %r15, %rax
        imul    -48(%rbp), %rax
        shl     $3, %rax
        lea     (%r11,%rax), %rdi       /* rdi = &C[k][0] */

        mov     -48(%rbp), %rcx         /* nl */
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
        pop     %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
