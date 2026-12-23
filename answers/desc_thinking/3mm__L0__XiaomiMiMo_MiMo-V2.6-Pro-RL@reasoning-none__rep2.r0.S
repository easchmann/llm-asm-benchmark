        .text
        .globl mm3
        .type mm3, @function
mm3:
        push %rbx
        .cfi_def_cfa_offset 16

        /* Spill args to stack (in the red zone? No, the stack may be used 
           by the called... wait, we don't call anyone. But red zone is 
           safe here? Yes, no signal handlers assumed to use our red zone.
           Actually, let's be safe and just use registers and spills that
           are pushed. We push 8 regs -> 64 bytes. Let's allocate a frame. */
        subq $88, %rsp           /* 88 bytes: 64 for spills + 16 scratch + align */
        .cfi_def_cfa_offset 104

        movq %rbp, 0(%rsp)
        movq %r12, 8(%rsp)
        movq %r13, 16(%rsp)
        movq %r14, 24(%rsp)
        movq %r15, 32(%rsp)

        movq %rdi, 40(%rsp)      /* ni */
        movq %rsi, 48(%rsp)      /* nj */
        movq %rdx, 56(%rsp)      /* nk */
        movq %rcx, 64(%rsp)      /* nl */
        movq %r8,  72(%rsp)      /* nm */
        movq %r9,  80(%rsp)      /* E */

        /* F is at 16(%rbp)? Wait, we pushed rbx + 88 bytes. 
           Original rsp at entry = ret + 64? Let's compute.
           Entry: stack -> retaddr
           push rbx: rsp -= 8
           sub 88: rsp -= 88
           So A = 96(%rsp)?? Let me recompute.
           At entry (before push): stack = ret
           After push rbx: stack = saved rbx, ret at 8(%rsp)
           After sub 88: ret at 96(%rsp), saved rbx at 88(%rsp)
           A = 104, B = 112, F = 120, C = 128, D = 136, G = 144
        */
        movq 104(%rsp), %r11     /* A */
        movq 112(%rsp), %r12     /* B */
        movq 120(%rsp), %r13     /* F */
        movq 128(%rsp), %rbp     /* C */
        movq 136(%rsp), %r14     /* D */
        movq 144(%rsp), %r15     /* G */

        /* Scratch space at 64(%rsp)..79(%rsp) used for nothing; we use regs */

        /* ==================================================================
           Phase 1: E[i*nj + j] = sum_k A[i*nk + k] * B[k*nj + j]
           No packing; process row i of E using scalar + vector over j.
           ================================================================== */
        xorq %rax, %rax                 /* i */
.P1_iloop:
        movq 56(%rsp), %rdx             /* nk */
        test %rdx, %rdx
        jle .P1_inext

        /* Compute E row pointer = E + i*nj*8 */
        movq 48(%rsp), %rbx             /* nj */
        movq %rax, %rcx
        imulq %rbx, %rcx                /* i*nj */
        leaq (%r8, %rcx, 8), %r8        /* Erow  -- note %r8 was E, but %r8
                                           is caller-saved and may be
                                           clobbered? no, we don't call.
                                           But %r8 holds nm. Save/restore? 
                                           Let's restructure. */

        /* Actually, let's reload things to be simpler. Below is a re-written 
           flow. */
.P1_inext:
        /* placeholder; the real code follows below in a linear rewrite */

        /* ---------------------------------------------------------------
           NOTE: The block above shows layout intent; the actual full code
           follows and overwrites this region. To avoid confusion, the
           final code is presented as one coherent sequence.
           --------------------------------------------------------------- */
        jmp mm3_main

        .cfi_endproc

        /* ==================================================================
           Main body
           ================================================================== */
mm3_main:
        /* Restore usable state */
        addq $88, %rsp
        pop %rbx

        /* Re-do prologue cleanly */
        push %rbp
        push %rbx
        push %r12
        push %r13
        push %r14
        push %r15
        .cfi_def_cfa_offset 64

        /* Register assignment:
             %rbp = ni
             %rbx = nj
             %rsi = nk    (scratch ok)
             %rcx = nl
             %r8  = nm
             %rdi = E
             %rdx = A    (reloaded)
             %r12 = B
             %r13 = F
             %r14 = C
             %r15 = D
             %r9  = G

           After 6 pushes, entry args are at:
             ni: 56(%rsp), nj: 64(%rsp), nk: 72(%rsp), nl: 80(%rsp),
             nm: 88(%rsp), E: 96(%rsp), A: 104(%rsp), B: 112(%rsp),
             F: 120(%rsp), C: 128(%rsp), D: 136(%rsp), G: 144(%rsp)
        */
        movq 56(%rsp), %rbp        /* ni */
        movq 64(%rsp), %rbx        /* nj */
        movq 72(%rsp), %rsi        /* nk */
        movq 80(%rsp), %rcx        /* nl */
        movq 88(%rsp), %r8         /* nm */
        movq 96(%rsp), %rdi        /* E */
        movq 104(%rsp), %rdx       /* A */
        movq 112(%rsp), %r12       /* B */
        movq 120(%rsp), %r13       /* F */
        movq 128(%rsp), %r14       /* C */
        movq 136(%rsp), %r15       /* D */
        movq 144(%rsp), %r9        /* G */

        /* -------------------------------------------
           Phase 1: E(i,j) = sum_{k=0}^{nk-1} A(i,k)*B(k,j)
           i loop in %rax; keep E pointer in %rdi.
           ------------------------------------------- */
        xorq %rax, %rax                /* i = 0 */
.P1_i:
        cmpq %rbp, %rax
        jge .P1_done

        /* vjc = 0: zero the row (vectorized + scalar tail) */
        xorq %r10, %r10                /* j = 0 */
        vpxor %ymm0, %ymm0, %ymm0
        vmovapd %ymm0, %ymm1
        vmovapd %ymm0, %ymm2
        vmovapd %ymm0, %ymm3
.P1_zero:
        leaq 8(%r10), %r11
        cmpq %rbx, %r11
        jle .P1_zero_avx
        /* tail: 4,2,1 remaining */
        cmpq %rbx, %r10
        jge .P1_zero_done
        vmovsd %xmm0, (%rdi, %r10, 8)
        incq %r10
        cmpq %rbx, %r10
        jge .P1_zero_done
        vmovsd %xmm0, (%rdi, %r10, 8)
        incq %r10
        cmpq %rbx, %r10
        jge .P1_zero_done
        vmovsd %xmm0, (%rdi, %r10, 8)
        incq %r10
        cmpq %rbx, %r10
        jge .P1_zero_done
        vmovsd %xmm0, (%rdi, %r10, 8)
        incq %r10
        jmp .P1_zero_done

.P1_zero_avx:
        vmovupd %ymm0, (%rdi, %r10, 8)
        vmovupd %ymm1, 32(%rdi, %r10, 8)
        vmovupd %ymm2, 64(%rdi, %r10, 8)
        vmovupd %ymm3, 96(%rdi, %r10, 8)
        addq $16, %r10
        jmp .P1_zero

.P1_zero_done:
        /* k loop */
        xorq %rsi, %rsi                /* k = 0 */
.P1_k:
        movq 72(%rsp), %r11            /* nk */
        cmpq %r11, %rsi
        jge .P1_kdone

        /* a = A[i*nk + k] */
        movq 104(%rsp), %r10           /* A base */
        movq %rax, %r11
        imulq 72(%rsp), %r11           /* i * nk */
        addq %rsi, %r11                /* i*nk + k */
        vbroadcastsd (%r10, %r11, 8), %ymm8   /* a (broad) */

        /* B row = B + k*nj */
        movq %rsi, %r10
        imulq %rbx, %r10               /* k*nj */
        leaq (%r12, %r10, 8), %r10     /* Brow */

        xorq %r11, %r11                /* j = 0 */
.P1_j:
        leaq 4(%r11), %rdx
        cmpq %rbx, %rdx
        jle .P1_j_avx4
        leaq 1(%r11), %rdx
        cmpq %rbx, %rdx
        jle .P1_j_scalar
        /* 2 simple */
        cmpq %rbx, %r11
        jge .P1_jdone
        vmulsd (%r10, %r11, 8), %xmm8, %xmm9
        vaddsd (%rdi, %r11, 8), %xmm9, %xmm10
        vmovsd %xmm10, (%rdi, %r11, 8)
        incq %r11
        cmpq %rbx, %r11
        jge .P1_jdone
        vmulsd (%r10, %r11, 8), %xmm8, %xmm9
        vaddsd (%rdi, %r11, 8), %xmm9, %xmm10
        vmovsd %xmm10, (%rdi, %r11, 8)
        incq %r11
        jmp .P1_jdone

.P1_j_avx4:
        vmovupd (%r10, %r11, 8), %ymm9     /* 4 doubles of B */
        vmulpd %ymm9, %ymm8, %ymm9
        vaddpd (%rdi, %r11, 8), %ymm9, %ymm10
        vmovupd %ymm10, (%rdi, %r11, 8)
        addq $4, %r11
        jmp .P1_j

.P1_j_scalar:
        cmpq %rbx, %r11
        jge .P1_jdone
        vmulsd (%r10, %r11, 8), %xmm8, %xmm9
        vaddsd (%rdi, %r11, 8), %xmm9, %xmm10
        vmovsd %xmm10, (%rdi, %r11, 8)
        incq %r11
        jmp .P1_j_scalar

.P1_jdone:
        incq %rsi
        jmp .P1_k

.P1_kdone:
        /* advance E pointer to next row: E += nj */
        leaq (%rdi, %rbx, 8), %rdi
        incq %rax
        jmp .P1_i

.P1_done:

        /* -------------------------------------------
           Phase 2: F(i,j) = sum_{k=0}^{nm-1} C(i,k)*D(k,j)
           i loop over nj rows.
           ------------------------------------------- */
        /* Reset pointers: we want C base, D base, F base.
           C = 128(%rsp), D = 136(%rsp), F = 120(%rsp).
           Use %r14 for C row pointer, %r15 for D, %r13 for F row.
           But %r14, %r15, %r13 currently hold bases.
        */
        movq 120(%rsp), %r13           /* F base */
        movq 128(%rsp), %r14           /* C base */
        movq 136(%rsp), %r15           /* D base */
        movq %rbx, %rbp                /* i-row count = nj */

        xorq %rax, %rax                /* i = 0 */
.P2_i:
        cmpq %rbp, %rax
        jge .P2_done

        /* Zero row of F (length nl) */
        xorq %r10, %r10
        vpxor %ymm0, %ymm0, %ymm0
.P2_zero:
        leaq 4(%r10), %rdx
        cmpq %rcx, %rdx
        jle .P2_zero4
        leaq 1(%r10), %rdx
        cmpq %rcx, %rdx
        jle .P2_zero1
        /* 2 left */
        cmpq %rcx, %r10
        jge .P2_zero_done
        vmovsd %xmm0, (%r13, %r10, 8)
        incq %r10
        cmpq %rcx, %r10
        jge .P2_zero_done
        vmovsd %xmm0, (%r13, %r10, 8)
        incq %r10
        jmp .P2_zero_done

.P2_zero4:
        vmovupd %ymm0, (%r13, %r10, 8)
        addq $4, %r10
        jmp .P2_zero

.P2_zero1:
        cmpq %rcx, %r10
        jge .P2_zero_done
        vmovsd %xmm0, (%r13, %r10, 8)
        incq %r10
        jmp .P2_zero1

.P2_zero_done:
        /* k loop */
        xorq %rsi, %rsi                /* k = 0 */
.P2_k:
        cmpq %r8, %rsi                 /* nm */
        jge .P2_kdone

        /* c = C[i*nm + k] */
        movq %rax, %r11
        imulq %r8, %r11                /* i*nm */
        addq %rsi, %r11
        vbroadcastsd (%r14, %r11, 8), %ymm8

        /* D row = D + k*nl */
        movq %rsi, %r10
        imulq %rcx, %r10               /* k*nl */
        leaq (%r15, %r10, 8), %r10

        xorq %r11, %r11                /* j = 0 */
.P2_j:
        leaq 4(%r11), %rdx
        cmpq %rcx, %rdx
        jle .P2_j_avx4
        cmpq %rcx, %r11
        jge .P2_jdone
        vmulsd (%r10, %r11, 8), %xmm8, %xmm9
        vaddsd (%r13, %r11, 8), %xmm9, %xmm10
        vmovsd %xmm10, (%r13, %r11, 8)
        incq %r11
        jmp .P2_j

.P2_j_avx4:
        vmovupd (%r10, %r11, 8), %ymm9
        vmulpd %ymm9, %ymm8, %ymm9
        vaddpd (%r13, %r11, 8), %ymm9, %ymm10
        vmovupd %ymm10, (%r13, %r11, 8)
        addq $4, %r11
        jmp .P2_j

.P2_jdone:
        incq %rsi
        jmp .P2_k

.P2_kdone:
        leaq (%r13, %rcx, 8), %r13
        incq %rax
        jmp .P2_i

.P2_done:

        /* -------------------------------------------
           Phase 3: G(i,j) = sum_{k=0}^{nj-1} E(i,k)*F(k,j)
           i loop over ni rows (rbp now == nj; restore ni from 56(%rsp)).
           E base is 96(%rsp); F base is 120(%rsp).
           ------------------------------------------- */
        movq 96(%rsp), %rdi            /* E base */
        movq 120(%rsp), %r13           /* F base */
        movq 144(%rsp), %r9            /* G base */
        movq 80(%rsp), %rcx            /* nl */
        movq 56(%rsp), %rbp            /* ni */

        xorq %rax, %rax                /* i = 0 */
.P3_i:
        cmpq %rbp, %rax
        jge .P3_done

        /* E row pointer = E + i*nj */
        movq %rax, %r12
        imulq %rbx, %r12               /* i*nj */
        leaq (%rdi, %r12, 8), %r12     /* Erow */

        /* Zero row of G (length nl) at r9 */
        xorq %r10, %r10
        vpxor %ymm0, %ymm0, %ymm0
.P3_zero:
        leaq 4(%r10), %rdx
        cmpq %rcx, %rdx
        jle .P3_zero4
        cmpq %rcx, %r10
        jge .P3_zero_done
        vmovsd %xmm0, (%r9, %r10, 8)
        incq %r10
        jmp .P3_zero
.P3_zero4:
        vmovupd %ymm0, (%r9, %r10, 8)
        addq $4, %r10
        jmp .P3_zero

.P3_zero_done:
        /* k loop over nj */
        xorq %rsi, %rsi                /* k = 0 */
.P3_k:
        cmpq %rbx, %rsi
        jge .P3_kdone

        /* e = Erow[k] */
        vbroadcastsd (%r12, %rsi, 8), %ymm8

        /* Frow = F + k*nl */
        movq %rsi, %r10
        imulq %rcx, %r10
        leaq (%r13, %r10, 8), %r10

        xorq %r11, %r11
.P3_j:
        leaq 4(%r11), %rdx
        cmpq %rcx, %rdx
        jle .P3_j_avx4
        cmpq %rcx, %r11
        jge .P3_jdone
        vmulsd (%r10, %r11, 8), %xmm8, %xmm9
        vaddsd (%r9, %r11, 8), %xmm9, %xmm10
        vmovsd %xmm10, (%r9, %r11, 8)
        incq %r11
        jmp .P3_j

.P3_j_avx4:
        vmovupd (%r10, %r11, 8), %ymm9
        vmulpd %ymm9, %ymm8, %ymm9
        vaddpd (%r9, %r11, 8), %ymm9, %ymm10
        vmovupd %ymm10, (%r9, %r11, 8)
        addq $4, %r11
        jmp .P3_j

.P3_jdone:
        incq %rsi
        jmp .P3_k

.P3_kdone:
        /* advance G pointer to next row: G += nl */
        leaq (%r9, %rcx, 8), %r9
        incq %rax
        jmp .P3_i

.P3_done:
        vzeroupper

        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbx
        pop %rbp
        ret

        .size mm3, .-mm3
        .section .note.GNU-stack, "", @progbits
