/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 *   D = beta * D + alpha * (A * B) * C
 *
 * A  : ni x nk       B  : nk x nj      C  : nj x nl
 * D  : ni x nl       tmp: ni x nj      (all row-major, tmp = scratch)
 *
 * Algorithm:
 *   phase 1 :  tmp = alpha * (A * B)              (tmp is workspace)
 *   phase 2 :  D   = tmp * C + beta * D
 *
 * GNU assembler, AT&T syntax, x86-64 SysV ABI.
 */

        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 5
mm2:
        /* ---------------- prologue: save callee-saved registers ---- */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $72, %rsp

        /*
         * Stack frame layout (rsp-relative):
         *   0  : ni      8 : nj     16 : nk     24 : nl
         *  32  : tmp    40 : A      48 : B      56 : C
         *  64  : D
         *
         * Incoming stack arguments (B, C, D) were at 8/16/24(%rsp)
         * at entry; after 6 pushes (48 bytes) + 72 bytes of locals
         * (120 bytes total) they are at 128/136/144(%rsp).
         */
        movq    %rdi, 0(%rsp)           /* ni  */
        movq    %rsi, 8(%rsp)           /* nj  */
        movq    %rdx, 16(%rsp)          /* nk  */
        movq    %rcx, 24(%rsp)          /* nl  */
        movq    %r8,  32(%rsp)          /* tmp */
        movq    %r9,  40(%rsp)          /* A   */
        movq    128(%rsp), %r8          /* B   */
        movq    %r8, 48(%rsp)
        movq    136(%rsp), %r8          /* C   */
        movq    %r8, 56(%rsp)
        movq    144(%rsp), %r8          /* D   */
        movq    %r8, 64(%rsp)

        vmovapd %xmm0, %xmm15           /* alpha */
        vmovapd %xmm1, %xmm14           /* beta  */


        /* ============================================================== */
        /* Phase 1 :  tmp = alpha * (A * B)                               */
        /* ============================================================== */
        movq    0(%rsp),  %r15          /* ni                */
        movq    8(%rsp),  %r13          /* nj                */
        movq    16(%rsp), %r14          /* nk                */
        movq    32(%rsp), %rbx          /* tmp base (row ptr)*/
        movq    40(%rsp), %rbp          /* A   base (row ptr)*/
        movq    48(%rsp), %r8           /* B   base          */
        xorl    %r12d, %r12d            /* i = 0             */

.Lp1_i:
        movq    %rbp, %rdi              /* A row walk (over k) */
        movq    %r8,  %rsi              /* B row walk (over k) */
        movq    %rbx, %rdx              /* tmp row base        */
        xorl    %r10d, %r10d            /* k = 0               */

.Lp1_k:
        vmovsd  (%rdi), %xmm0           /* a = A[i,k]                    */
        vbroadcastsd %xmm0, %ymm0       /* broadcast a across ymm0       */

        movq    %rsi, %rcx              /* src walk : B[k,0..nj)         */
        movq    %rdx, %r9               /* dst walk : tmp[i,0..nj)       */
        movq    %r13, %rax              /* n = nj                        */
        movq    %rax, %r11
        shrq    $2, %rax                /* 4-double blocks               */
        andq    $3, %r11                /* scalar remainder              */

        testq   %rax, %rax
        jz      .Lp1_vec_done
        testq   %r10, %r10              /* k == 0 ?  store : accumulate  */
        jnz     .Lp1_acc_vec

.Lp1_set_vec:
        vmovupd (%rcx), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r9)
        addq    $32, %rcx
        addq    $32, %r9
        decq    %rax
        jnz     .Lp1_set_vec
        jmp     .Lp1_vec_done

.Lp1_acc_vec:
        vmovupd (%rcx), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r9), %ymm1, %ymm1
        vmovupd %ymm1, (%r9)
        addq    $32, %rcx
        addq    $32, %r9
        decq    %rax
        jnz     .Lp1_acc_vec

.Lp1_vec_done:
        testq   %r11, %r11
        jz      .Lp1_j_done
        testq   %r10, %r10
        jnz     .Lp1_acc_sca

.Lp1_set_sca:
        vmovsd  (%rcx), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r9)
        addq    $8, %rcx
        addq    $8, %r9
        decq    %r11
        jnz     .Lp1_set_sca
        jmp     .Lp1_j_done

.Lp1_acc_sca:
        vmovsd  (%rcx), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r9), %xmm1, %xmm1
        vmovsd  %xmm1, (%r9)
        addq    $8, %rcx
        addq    $8, %r9
        decq    %r11
        jnz     .Lp1_acc_sca

.Lp1_j_done:
        addq    $8, %rdi                /* A walk ++            */
        leaq    (%rsi, %r13, 8), %rsi   /* B walk += nj * 8     */
        incq    %r10                    /* k++                  */
        cmpq    %r14, %r10
        jb      .Lp1_k

        /* ---- scale the finished row by alpha : tmp[i,*] *= alpha ---- */
        vbroadcastsd %xmm15, %ymm3
        movq    %rdx, %r9
        movq    %r13, %rax
        shrq    $2, %rax
        jz      .Lp1_scale_sca
.Lp1_scale_vec:
        vmovupd (%r9), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm1, (%r9)
        addq    $32, %r9
        decq    %rax
        jnz     .Lp1_scale_vec
.Lp1_scale_sca:
        movq    %r13, %r11
        andq    $3, %r11
        jz      .Lp1_scale_done
.Lp1_scale_loop:
        vmovsd  (%r9), %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vmovsd  %xmm1, (%r9)
        addq    $8, %r9
        decq    %r11
        jnz     .Lp1_scale_loop
.Lp1_scale_done:

        leaq    (%rbp, %r14, 8), %rbp   /* A  row += nk * 8      */
        leaq    (%rbx, %r13, 8), %rbx   /* tmp row += nj * 8     */
        incq    %r12                    /* i++                   */
        cmpq    %r15, %r12
        jb      .Lp1_i


        /* ============================================================== */
        /* Phase 2 :  D = tmp * C + beta * D                              */
        /* ============================================================== */
        movq    0(%rsp),  %r15          /* ni                       */
        movq    8(%rsp),  %r13          /* nj                       */
        movq    24(%rsp), %r14          /* nl                       */
        movq    32(%rsp), %r12          /* tmp base (row ptr)       */
        movq    56(%rsp), %r8           /* C base                   */
        movq    64(%rsp), %rbx          /* D base (row ptr)         */
        xorl    %ebp, %ebp              /* i = 0                    */

.Lp2_i:
        movq    %r12, %rsi              /* tmp row walk (over j)    */
        movq    %r8,  %rdi              /* C   row walk (over j)    */
        movq    %rbx, %rdx              /* D   row base             */
        xorl    %r10d, %r10d            /* j = 0                    */

.Lp2_j:
        vmovsd  (%rsi), %xmm0           /* t = tmp[i,j]             */
        vbroadcastsd %xmm0, %ymm0

        movq    %rdi, %rcx              /* src walk : C[j,0..nl)    */
        movq    %rdx, %r9               /* dst walk : D[i,0..nl)    */
        movq    %r14, %rax              /* n = nl                   */
        movq    %rax, %r11
        shrq    $2, %rax
        andq    $3, %r11

        testq   %r10, %r10
        jnz     .Lp2_acc_check          /* j > 0 : plain accumulate */

        /* ---- j == 0 : D = beta * D + t * C[0,*] ---- */
        vbroadcastsd %xmm14, %ymm2      /* broadcast beta           */
        testq   %rax, %rax
        jz      .Lp2_bet_sca
.Lp2_bet_vec:
        vmovupd (%r9), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vmovupd (%rcx), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm1, (%r9)
        addq    $32, %rcx
        addq    $32, %r9
        decq    %rax
        jnz     .Lp2_bet_vec
        jmp     .Lp2_vec_done

.Lp2_acc_check:
        testq   %rax, %rax
        jz      .Lp2_vec_done

        /* ---- j > 0 : D += t * C[j,*] ---- */
.Lp2_acc_vec:
        vmovupd (%rcx), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r9), %ymm1, %ymm1
        vmovupd %ymm1, (%r9)
        addq    $32, %rcx
        addq    $32, %r9
        decq    %rax
        jnz     .Lp2_acc_vec

.Lp2_vec_done:
        testq   %r11, %r11
        jz      .Lp2_l_done
        testq   %r10, %r10
        jnz     .Lp2_acc_sca

.Lp2_bet_sca:
        vmovsd  (%r9), %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1
        vmovsd  (%rcx), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        vmovsd  %xmm1, (%r9)
        addq    $8, %rcx
        addq    $8, %r9
        decq    %r11
        jnz     .Lp2_bet_sca
        jmp     .Lp2_l_done

.Lp2_acc_sca:
        vmovsd  (%rcx), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r9), %xmm1, %xmm1
        vmovsd  %xmm1, (%r9)
        addq    $8, %rcx
        addq    $8, %r9
        decq    %r11
        jnz     .Lp2_acc_sca

.Lp2_l_done:
        addq    $8, %rsi                /* tmp row walk ++          */
        leaq    (%rdi, %r14, 8), %rdi   /* C row += nl * 8          */
        incq    %r10                    /* j++                      */
        cmpq    %r13, %r10
        jb      .Lp2_j

        leaq    (%r12, %r13, 8), %r12   /* tmp row += nj * 8        */
        leaq    (%rbx, %r14, 8), %rbx   /* D   row += nl * 8        */
        incq    %rbp                    /* i++                      */
        cmpq    %r15, %rbp
        jb      .Lp2_i


        /* ---------------------- epilogue ----------------------------- */
        addq    $72, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
