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
        subq $56, %rsp

        /* Save all incoming arguments to the stack frame.
           Argument offsets (from current %rsp = entry_rsp - 48 - 56 = entry_rsp - 104):
             ni = 104(%rsp), nj = 112(%rsp), nk = 120(%rsp), nl = 128(%rsp),
             nm = 136(%rsp), E = 144(%rsp), A = 152(%rsp), B = 160(%rsp),
             F = 168(%rsp), C = 176(%rsp), D = 184(%rsp), G = 192(%rsp) */

        movq %rdi, %r12                /* r12 <- ni */
        movq %rsi, %r13                /* r13 <- nj */
        movq %rdx, %r14                /* r14 <- nk */
        movq %rcx, %r15                /* r15 <- nl */
        movq %r8, 0(%rsp)              /* nm */
        movq %r9, 8(%rsp)              /* E */

        /* Copy incoming stack args to our frame (offsets 152..192 ->
           saved at 16(%rsp)..64(%rsp)) */
        movq 152(%rsp), %rax
        movq %rax, 16(%rsp)            /* A */
        movq 160(%rsp), %rax
        movq %rax, 24(%rsp)            /* B */
        movq 168(%rsp), %rax
        movq %rax, 32(%rsp)            /* F */
        movq 176(%rsp), %rax
        movq %rax, 40(%rsp)            /* C */
        movq 184(%rsp), %rax
        movq %rax, 48(%rsp)            /* D */
        movq 192(%rsp), %rax
        movq %rax, 56(%rsp)            /* G */

        /* ==================================================================
           Phase 1: E[i*nj + j] = sum_k A[i*nk + k] * B[k*nj + j]
             r12 = ni, r13 = nj, r14 = nk
             r15 is free for reuse here (nl saved at slot? no).
             Let's keep: rbp = A base, rbx = B base, and rdi = E ptr walking.
           ================================================================== */

        movq 16(%rsp), %rbp            /* A base */
        movq 24(%rsp), %rbx            /* B base */
        movq 8(%rsp), %rdi             /* E base */

        xorq %rax, %rax                /* i = 0 */
.P1_i:
        cmpq %r12, %rax
        jge .P1_done

        /* Zero row of E (nj doubles at %rdi) */
        xorq %r10, %r10
        vpxor %ymm0, %ymm0, %ymm0
.P1_zero:
        movq %r13, %rdx
        subq %r10, %rdx
        cmpq $16, %rdx
        jge .P1_zero16
        cmpq $4, %rdx
        jge .P1_zero4
        cmpq $1, %rdx
        jge .P1_zero1
        jmp .P1_zero_done
.P1_zero16:
        vmovapd %ymm0, (%rdi, %r10, 8)
        vmovapd %ymm0, 32(%rdi, %r10, 8)
        vmovapd %ymm0, 64(%rdi, %r10, 8)
        vmovapd %ymm0, 96(%rdi, %r10, 8)
        addq $16, %r10
        jmp .P1_zero
.P1_zero4:
        vmovapd %ymm0, (%rdi, %r10, 8)
        addq $4, %r10
        jmp .P1_zero
.P1_zero1:
        vmovsd %xmm0, (%rdi, %r10, 8)
        incq %r10
        jmp .P1_zero
.P1_zero_done:

        /* k loop */
        xorq %r11, %r11                /* k = 0 */
.P1_k:
        cmpq %r14, %r11
        jge .P1_kdone

        /* a = A[i*nk + k] */
        movq %rax, %rcx
        imulq %r14, %rcx               /* i*nk */
        addq %r11, %rcx
        vbroadcastsd 0(%rbp, %rcx, 8), %ymm8

        /* Brow = B + k*nj */
        movq %r11, %rdx
        imulq %r13, %rdx               /* k*nj */
        leaq 0(%rbx, %rdx, 8), %rdx

        xorq %r10, %r10                /* j = 0 */
.P1_j:
        movq %r13, %rcx
        subq %r10, %rcx
        cmpq $4, %rcx
        jge .P1_j_avx
        cmpq $1, %rcx
        jge .P1_j_scalar
        jmp .P1_jdone
.P1_j_avx:
        vmovupd (%rdx, %r10, 8), %ymm9
        vmulpd %ymm9, %ymm8, %ymm9
        vaddpd (%rdi, %r10, 8), %ymm9, %ymm10
        vmovupd %ymm10, (%rdi, %r10, 8)
        addq $4, %r10
        jmp .P1_j
.P1_j_scalar:
        vmulsd %xmm8, (%rdx, %r10, 8), %xmm9
        vaddsd (%rdi, %r10, 8), %xmm9, %xmm10
        vmovsd %xmm10, (%rdi, %r10, 8)
        incq %r10
        jmp .P1_j
.P1_jdone:
        incq %r11
        jmp .P1_k
.P1_kdone:

        leaq (%rdi, %r13, 8), %rdi     /* E += nj */
        incq %rax
        jmp .P1_i
.P1_done:

        /* ==================================================================
           Phase 2: F[i*nl + j] = sum_k C[i*nm + k] * D[k*nl + j]
             i loop over nj rows; r13 = nj (row count), r15 = nl
           ================================================================== */
        movq 40(%rsp), %rbp            /* C base */
        movq 48(%rsp), %rbx            /* D base */
        movq 32(%rsp), %rdi            /* F base */
        movq 0(%rsp), %r14             /* nm */

        xorq %rax, %rax                /* i = 0 */
.P2_i:
        cmpq %r13, %rax
        jge .P2_done

        /* Zero row of F (nl doubles) */
        xorq %r10, %r10
        vpxor %ymm0, %ymm0, %ymm0
.P2_zero:
        movq %r15, %rdx
        subq %r10, %rdx
        cmpq $16, %rdx
        jge .P2_zero16
        cmpq $4, %rdx
        jge .P2_zero4
        cmpq $1, %rdx
        jge .P2_zero1
        jmp .P2_zero_done
.P2_zero16:
        vmovapd %ymm0, (%rdi, %r10, 8)
        vmovapd %ymm0, 32(%rdi, %r10, 8)
        vmovapd %ymm0, 64(%rdi, %r10, 8)
        vmovapd %ymm0, 96(%rdi, %r10, 8)
        addq $16, %r10
        jmp .P2_zero
.P2_zero4:
        vmovapd %ymm0, (%rdi, %r10, 8)
        addq $4, %r10
        jmp .P2_zero
.P2_zero1:
        vmovsd %xmm0, (%rdi, %r10, 8)
        incq %r10
        jmp .P2_zero
.P2_zero_done:

        xorq %r11, %r11                /* k = 0 */
.P2_k:
        cmpq %r14, %r11
        jge .P2_kdone

        movq %rax, %rcx
        imulq %r14, %rcx               /* i*nm */
        addq %r11, %rcx
        vbroadcastsd 0(%rbp, %rcx, 8), %ymm8

        movq %r11, %rdx
        imulq %r15, %rdx               /* k*nl */
        leaq 0(%rbx, %rdx, 8), %rdx

        xorq %r10, %r10
.P2_j:
        movq %r15, %rcx
        subq %r10, %rcx
        cmpq $4, %rcx
        jge .P2_j_avx
        cmpq $1, %rcx
        jge .P2_j_scalar
        jmp .P2_jdone
.P2_j_avx:
        vmovupd (%rdx, %r10, 8), %ymm9
        vmulpd %ymm9, %ymm8, %ymm9
        vaddpd (%rdi, %r10, 8), %ymm9, %ymm10
        vmovupd %ymm10, (%rdi, %r10, 8)
        addq $4, %r10
        jmp .P2_j
.P2_j_scalar:
        vmulsd %xmm8, (%rdx, %r10, 8), %xmm9
        vaddsd (%rdi, %r10, 8), %xmm9, %xmm10
        vmovsd %xmm10, (%rdi, %r10, 8)
        incq %r10
        jmp .P2_j
.P2_jdone:
        incq %r11
        jmp .P2_k
.P2_kdone:

        leaq (%rdi, %r15, 8), %rdi     /* F += nl */
        incq %rax
        jmp .P2_i
.P2_done:

        /* ==================================================================
           Phase 3: G[i*nl + j] = sum_k E[i*nj + k] * F[k*nl + j]
             i loop over ni rows; r12 = ni, r13 = nj, r15 = nl
           ================================================================== */
        movq 8(%rsp), %rbp             /* E base */
        movq 32(%rsp), %rbx            /* F base */
        movq 56(%rsp), %rdi            /* G base */

        xorq %rax, %rax                /* i = 0 */
.P3_i:
        cmpq %r12, %rax
        jge .P3_done

        /* Erow = E + i*nj */
        movq %rax, %r14
        imulq %r13, %r14
        leaq 0(%rbp, %r14, 8), %r14

        /* Zero row of G (nl doubles at %rdi) */
        xorq %r10, %r10
        vpxor %ymm0, %ymm0, %ymm0
.P3_zero:
        movq %r15, %rdx
        subq %r10, %rdx
        cmpq $16, %rdx
        jge .P3_zero16
        cmpq $4, %rdx
        jge .P3_zero4
        cmpq $1, %rdx
        jge .P3_zero1
        jmp .P3_zero_done
.P3_zero16:
        vmovapd %ymm0, (%rdi, %r10, 8)
        vmovapd %ymm0, 32(%rdi, %r10, 8)
        vmovapd %ymm0, 64(%rdi, %r10, 8)
        vmovapd %ymm0, 96(%rdi, %r10, 8)
        addq $16, %r10
        jmp .P3_zero
.P3_zero4:
        vmovapd %ymm0, (%rdi, %r10, 8)
        addq $4, %r10
        jmp .P3_zero
.P3_zero1:
        vmovsd %xmm0, (%rdi, %r10, 8)
        incq %r10
        jmp .P3_zero
.P3_zero_done:

        xorq %r11, %r11                /* k = 0 */
.P3_k:
        cmpq %r13, %r11
        jge .P3_kdone

        /* e = Erow[k] */
        vbroadcastsd (%r14, %r11, 8), %ymm8

        /* Frow = F + k*nl */
        movq %r11, %rdx
        imulq %r15, %rdx
        leaq 0(%rbx, %rdx, 8), %rdx

        xorq %r10, %r10
.P3_j:
        movq %r15, %rcx
        subq %r10, %rcx
        cmpq $4, %rcx
        jge .P3_j_avx
        cmpq $1, %rcx
        jge .P3_j_scalar
        jmp .P3_jdone
.P3_j_avx:
        vmovupd (%rdx, %r10, 8), %ymm9
        vmulpd %ymm9, %ymm8, %ymm9
        vaddpd (%rdi, %r10, 8), %ymm9, %ymm10
        vmovupd %ymm10, (%rdi, %r10, 8)
        addq $4, %r10
        jmp .P3_j
.P3_j_scalar:
        vmulsd %xmm8, (%rdx, %r10, 8), %xmm9
        vaddsd (%rdi, %r10, 8), %xmm9, %xmm10
        vmovsd %xmm10, (%rdi, %r10, 8)
        incq %r10
        jmp .P3_j
.P3_jdone:
        incq %r11
        jmp .P3_k
.P3_kdone:

        leaq (%rdi, %r15, 8), %rdi     /* G += nl */
        incq %rax
        jmp .P3_i
.P3_done:

        vzeroupper

        addq $56, %rsp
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
