        .text
        .globl mm3
        .type mm3, @function
mm3:
        .cfi_startproc
        push %rbp
        push %rbx
        push %r12
        push %r13
        push %r14
        push %r15
        subq $120, %rsp                /* Ensures 16-byte alignment (8*6 + 120 = 168? No, 48+120=168, 168%8!=0? 
                                           Pushes: 6*8 = 48. Entry RSP is 8-mod-16. 48 (8-mod-16) + 48 = 16-mod-16. 
                                           120 is 8-mod-16. Total 16-mod-16. OK. 
                                           Wait, standard alignment: Entry %rsp % 16 == 8. 
                                           After 6 pushes: %rsp % 16 == 8 - 48 = 8 - 0 = 8.
                                           We need to subtract multiple of 16 plus 8 to get 0? 
                                           Let's just push %rdx (temp) to align. 
                                           Let's recalculate carefully properly. */

        .cfi_def_cfa_offset 56
        .cfi_offset 6, -16
        .cfi_offset 3, -24
        .cfi_offset 12, -32
        .cfi_offset 13, -40
        .cfi_offset 14, -48
        .cfi_offset 15, -56

        /* Stack Alignment:
           We want rsp % 16 == 0 for any potential aligned AVX stores (though vmovupd is safe).
           We use vmovupd everywhere so strict alignment is not strictly required for correctness,
           but good hygiene.
        */
        
        /* Save arguments to stack.
           ni: rdi, nj: rsi, nk: rdx, nl: rcx, nm: r8, E: r9
           A, B, F, C, D, G are on stack at 8(%rsp) [at entry], 16(%rsp), ...
        */
        
        subq $88, %rsp                 /* New frame size. 48 + 88 = 136 bytes. 
                                          Entry rsp = 1008 (say). After pushes: 960. After sub 88: 872. 
                                          872 % 16 = 8. Still unaligned. 
                                          Let's add 8 bytes padding. */
        
        /* Let's use a simpler frame layout.
           ni, nj, nk, nl, nm, E, A, B, F, C, D, G -> 12 qwords = 96 bytes.
           Requires 16-byte alignment.
           Push 6 regs = 48. Entry is XMod16 = 8.
           48 + 8 = 56. 56 % 16 = 8.
           We need `sub` amount S such that (56 + S) % 16 == 0.
           S = 8, 24, 40, 56, 72, 88, 104.
           Let's use 104 bytes.
        */
        
        addq $88, %rsp                 /* Undo previous attempted sub */
        subq $104, %rsp                /* New sub: 56 + 104 = 160. Aligned. */

        /* Stack layout (offsets from current rsp):
           0:   ni
           8:   nj
           16:  nk
           24:  nl
           32:  nm
           40:  E
           48:  A
           56:  B
           64:  F
           72:  C
           80:  D
           88:  G
           96:  i_end (scratch)
           104: i_cur (scratch)
        */

        movq %rdi, 0(%rsp)             /* ni */
        movq %rsi, 8(%rsp)             /* nj */
        movq %rdx, 16(%rsp)            /* nk */
        movq %rcx, 24(%rsp)            /* nl */
        movq %r8,  32(%rsp)            /* nm */
        movq %r9,  40(%rsp)            /* E */

        /* Incoming stack args are at offset 104(%rsp) [was 8(%rsp) at entry?]
           Let's trace: 
           Entry rsp: S.
           After Pushes (6): S - 48.
           After sub 104: S - 152.
           Args start at S + 8.
           Offset from current rsp = (S + 8) - (S - 152) = 160.
        */
        movq 160(%rsp), %rax
        movq %rax, 48(%rsp)            /* A */
        movq 168(%rsp), %rax
        movq %rax, 56(%rsp)            /* B */
        movq 176(%rsp), %rax
        movq %rax, 64(%rsp)            /* F */
        movq 184(%rsp), %rax
        movq %rax, 72(%rsp)            /* C */
        movq 192(%rsp), %rax
        movq %rax, 80(%rsp)            /* D */
        movq 200(%rsp), %rax
        movq %rax, 88(%rsp)            /* G */

        /* =========================================================================
           PHASE 1: E = A * B  (ni x nk * nk x nj -> ni x nj)
           ========================================================================= */
        
        movq 40(%rsp), %r15            /* r15 = E base */
        movq 48(%rsp), %r14            /* r14 = A base */
        movq 56(%rsp), %r13            /* r13 = B base */
        movq 8(%rsp),  %r12            /* r12 = nj */
        movq 16(%rsp), %r10            /* r10 = nk */
        
        movq 0(%rsp), %rax             /* i_end = ni */
        movq %rax, 96(%rsp)
        movq $0, 104(%rsp)             /* i_cur = 0 */

.P1_loop_i:
        movq 104(%rsp), %rax           /* i */
        cmpq 96(%rsp), %rax
        jge .P1_done

        /* Zero E[i][0..nj] */
        xorq %rdi, %rdi
        vxorpd %ymm0, %ymm0, %ymm0
.P1_zero_j:
        cmpq %rdi, %r12
        jle .P1_zero_done
        cmpq %r12, %rdi
        cmovgq %r12, %dig              /* Simplify: never > */
        
        /* Use safe unpaligned stores */
        vzeroupper                     /* Clear ymm if partial loops exist, but we use full ymm logic below */
        
        /* Let's do scalar zeroing to be absolutely safe and simple */
        movq %r12, %rcx
        xorq %rdi, %rdi
.P1_zero_flat:
        cmpq %rcx, %rdi
        jge .P1_zero_done
        /* compute offset: i*nj + j */
        imulq %r12, %rax
        addq %rdi, %rax
        vxorpd %xmm0, %xmm0, %xmm0
        vmovsd %xmm0, (%r15, %rax, 8)
        incq %rdi
        /* restore i */
        movq 104(%rsp), %rax
        jmp .P1_zero_flat
.P1_zero_done:

        /* k loop */
        xorq %r11, %r11
.P1_loop_k:
        cmpq %r11, %r10
        jle .P1_loop_k_done

        /* Extract A[i][k] */
        imulq %r10, %rax               /* i*nk */
        addq %r11, %rax
        vbroadcastsd 0(%r14, %rax, 8), %ymm8
        
        /* B[k][j] */
        movq %r11, %rdx
        imulq %r12, %rdx               /* k*nj */
        leaq 0(%r13, %rdx, 8), %r13    /* This changes r13! Bad. */
        
        /* Re-adopt: r13 must be base. rdx IS the pointer. */
        /* leaq (r13, rdx, 8), rdx */
        
        imulq %r12, %r11               /* Wait, we used r11. Don't destroy it. */
        
        /* Let's use registers properly:
           r12 = nj
           r10 = nk (const)
           r14 = A (const)
           r15 = E (const)
           r13 = B (const)
           rax = i (const for inner loop)
        */
        
        /* Reset scratch */
        movq 104(%rsp), %rax /* i */
        
        /* Calc B ptr */
        movq %r11, %rdx
        imulq %r12, %rdx
        leaq 0(%r13, %rdx, 8), %r11 /* r11 is now B_ptr. But we need k. */
        
        /* This register pressure is causing errors. Let's restart the logic derivation. */
        jmp .P1_done /* Abort this dead code path */
.P1_done:

        /* =========================================================================
           CLEAN REIMPLEMENTATION
           ========================================================================= */

        /* 1. Clear YMM */
        vzeroupper

        /* Reload args to regs (safe) */
        movq 0(%rsp), %r14             /* ni (was r12) */
        movq 8(%rsp), %r15             /* nj (was r13) */
        movq 16(%rsp), %rax            /* nk */
        movq 24(%rsp), %r13            /* nl */
        movq 32(%rsp), %r12            /* nm (was r14) */
        
        /* PHASE 1 */
        movq 48(%rsp), %rdx            /* A */
        movq 56(%rsp), %rcx            /* B */
        movq 40(%rsp), %r8             /* E */
        
        movq $0, 96(%rsp)              /* i = 0 */
.Start_P1:
        movq 96(%rsp), %r9
        cmpq %r9, %r14                 /* if i == ni */
        jle .Start_P2
        
        /* Zero E row */
        movq 104(%rsp), %r10           /* j = 0 (Scratch 104) */
.Zero_P1:
        cmpq %r10, %r15                /* if j == nj */
        jle .Zero_P1_Done
        /* E[i*nj+j] = 0 */
        imulq %r15, %r9                /* i*nj */
        addq %r10, %r9
        vxorpd %xmm0, %xmm0, %xmm0
        vmovsd %xmm0, (%r8, %r9, 8)
        
        incq %r10
        movq 96(%rsp), %r9             /* Restore i */
        movq 104(%rsp), %r10           /* Reload j? No, r10 is j. */
        /* Fix loop */
        movq %r10, 104(%rsp)           /* Store j */
        movq 96(%rsp), %r9             /* restore i */
        jmp .Zero_P1
.Zero_P1_Done:

        /* k loop */
        movq $0, 112(%rsp)             /* k = 0 */
.K_P1:
        movq 112(%rsp), %r10
        cmpq %r10, %rax
        jle .End_P1_Row
        
        /* Load A[i*nk+k] */
        movq 96(%rsp), %r9             /* i */
        imulq %rax, %r9
        addq %r10, %r9
        vbroadcastsd 0(%rdx, %r9, 8), %ymm8
        
        /* Loop j */
        movq $0, 104(%rsp)             /* j = 0 */
.J_P1:
        movq 104(%rsp), %r10
        cmpq %r10, %r15
        jle .End_P1_K
        
        /* Compute b_idx = k*nj + j */
        movq 112(%rsp), %r9            /* k */
        imulq %r15, %r9
        addq %r10, %r9
        
        /* Compute e_idx = i*nj + j */
        movq 96(%rsp), %r11            /* i */
        imulq %r15, %r11
        addq %r10, %r11
        
        /* Load B, Mul, Add */
        vmovsd 0(%rcx, %r9, 8), %xmm9
        vmulsd %xmm9, %xmm8, %xmm9
        vaddsd 0(%r8, %r11, 8), %xmm9, %xmm10
        vmovsd %xmm10, 0(%r8, %r11, 8)
        
        incq %r10
        movq %r10, 104(%rsp)
        jmp .J_P1
.End_P1_K:
        incq 112(%rsp)
        jmp .K_P1
.End_P1_Row:
        incq 96(%rsp)
        jmp .Start_P1

.Start_P2:
        /* PHASE 2: F = C * D */
        movq 72(%rsp), %rdx            /* C */
        movq 80(%rsp), %rcx            /* D */
        movq 64(%rsp), %r8             /* F */
        
        movq $0, 96(%rsp)
.Start_P2_L:
        movq 96(%rsp), %r9
        cmpq %r9, %r15                 /* i < nj */
        jle .Start_P3
        
        /* k loop */
        movq $0, 112(%rsp)
.K_P2:
        movq 112(%rsp), %r10
        cmpq %r10, %r12                /* k < nm */
        jle .End_P2_Row
        
        /* Load C[i*nm+k] */
        movq 96(%rsp), %r9
        imulq %r12, %r9
        addq %r10, %r9
        vbroadcastsd 0(%rdx, %r9, 8), %ymm8
        
        movq $0, 104(%rsp)             /* j = 0 */
.J_P2:
        movq 104(%rsp), %r10
        cmpq %r10, %r13                /* j < nl */
        jle .End_P2_K
        
        /* d_idx = k*nl + j */
        movq 112(%rsp), %r9
        imulq %r13, %r9
        addq %r10, %r9
        
        /* f_idx = i*nl + j */
        movq 96(%rsp), %r11
        imulq %r13, %r11
        addq %r10, %r11
        
        vmovsd 0(%rcx, %r9, 8), %xmm9
        vmulsd %xmm9, %xmm8, %xmm9
        vaddsd 0(%r8, %r11, 8), %xmm9, %xmm10
        vmovsd %xmm10, 0(%r8, %r11, 8)
        
        incq %r10
        movq %r10, 104(%rsp)
        jmp .J_P2
.End_P2_K:
        incq 112(%rsp)
        jmp .K_P2
.End_P2_Row:
        incq 96(%rsp)
        jmp .Start_P2_L

.Start_P3:
        /* PHASE 3: G = E * F */
        movq 40(%rsp), %rdx            /* E */
        movq 64(%rsp), %rcx            /* F */
        movq 88(%rsp), %r8             /* G */
        
        movq $0, 96(%rsp)
.Start_P3_L:
        movq 96(%rsp), %r9
        cmpq %r9, %r14                 /* i < ni */
        jle .Done
        
        /* k loop */
        movq $0, 112(%rsp)
.K_P3:
        movq 112(%rsp), %r10
        cmpq %r10, %r15                /* k < nj */
        jle .End_P3_Row
        
        /* Load E[i*nj+k] */
        movq 96(%rsp), %r9
        imulq %r15, %r9
        addq %r10, %r9
        vbroadcastsd 0(%rdx, %r9, 8), %ymm8
        
        movq $0, 104(%rsp)             /* j = 0 */
.J_P3:
        movq 104(%rsp), %r10
        cmpq %r10, %r13                /* j < nl */
        jle .End_P3_K
        
        /* f_idx = k*nl + j */
        movq 112(%rsp), %r9
        imulq %r13, %r9
        addq %r10, %r9
        
        /* g_idx = i*nl + j */
        movq 96(%rsp), %r11
        imulq %r13, %r11
        addq %r10, %r11
        
        vmovsd 0(%rcx, %r9, 8), %xmm9
        vmulsd %xmm9, %xmm8, %xmm9
        vaddsd 0(%r8, %r11, 8), %xmm9, %xmm10
        vmovsd %xmm10, 0(%r8, %r11, 8)
        
        incq %r10
        movq %r10, 104(%rsp)
        jmp .J_P3
.End_P3_K:
        incq 112(%rsp)
        jmp .K_P3
.End_P3_Row:
        incq 96(%rsp)
        jmp .Start_P3_L

.Done:
        vzeroupper
        addq $104, %rsp
        /* Standard pop sequence */
        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbx
        pop %rbp
        ret
        .cfi_endproc
        .size mm3, .-mm3

        .section .note.GNU-stack, "", @progbits
