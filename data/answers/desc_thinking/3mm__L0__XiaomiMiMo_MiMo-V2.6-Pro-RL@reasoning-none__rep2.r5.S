        .text
        .globl mm3
        .type mm3, @function
mm3:
        .cfi_startproc
        pushq %rbp
        .cfi_def_cfa_offset 16
        .cfi_offset 6, -16
        pushq %rbx
        .cfi_def_cfa_offset 24
        .cfi_offset 3, -24
        pushq %r12
        .cfi_def_cfa_offset 32
        .cfi_offset 12, -32
        pushq %r13
        .cfi_def_cfa_offset 40
        .cfi_offset 13, -40
        pushq %r14
        .cfi_def_cfa_offset 48
        .cfi_offset 14, -48
        pushq %r15
        .cfi_def_cfa_offset 56
        .cfi_offset 15, -56
        subq $104, %rsp
        .cfi_def_cfa_offset 160

        /* stack from rsp:
           0   ni
           8   nj
           16  nk
           24  nl
           32  nm
           40  E
           48  A
           56  B
           64  F
           72  C
           80  D
           88  G */

        movq %rdi, 0(%rsp)             /* ni */
        movq %rsi, 8(%rsp)             /* nj */
        movq %rdx, 16(%rsp)            /* nk */
        movq %rcx, 24(%rsp)            /* nl */
        movq %r8, 32(%rsp)             /* nm */
        movq %r9, 40(%rsp)             /* E */

        /* 7th..12th args at 160(%rsp)..200(%rsp) */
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

        /* ---------- PHASE 1: E = A * B → AB ---------- */
        /* E_ij = sum_k A_ik * B_kj  (nk terms).    */
        /* AB_ij = sum_k B_kj * A_ik  (nk terms).    */

        movq 0(%rsp), %r8              /* ni */
        movq 8(%rsp), %r9              /* nj */
        movq 16(%rsp), %r10            /* nk */
        movq 40(%rsp), %r11            /* E */
        movq 48(%rsp), %r12            /* A */
        movq 56(%rsp), %r13            /* B */

        xorq %r14, %r14                /* i = 0 */
.P1_i:
        cmpq %r8, %r14
        jge .P1_done

        /* zero row i of E (nj doubles) */
        movq %r14, %rax
        imulq %r9, %rax
        leaq (%r11, %rax, 8), %rdi
        movq %r9, %rdx
        shlq $3, %rdx
        xorq %eax, %eax
        movq %rdi, %rcx
        rep stosb

        xorq %r15, %r15                /* k = 0 */
.P1_k:
        cmpq %r10, %r15
        jge .P1_kend

        /* bcast A[i*nk+k] */
        movq %r14, %rax
        imulq %r10, %rax
        addq %r15, %rax
        vbroadcastsd (%r12, %rax, 8), %ymm15

        /* j vector loop */
        xorq %rcx, %rcx
        movq %r9, %rdi
        shrq $2, %rdi
        testq %rdi, %rdi
        jz .P1_jtail
.P1_jv:
        movq %r15, %rax
        imulq %r9, %rax
        addq %rcx, %rax
        vmovupd (%r13, %rax, 8), %ymm8
        vmulpd %ymm15, %ymm8, %ymm8
        movq %r14, %rax
        imulq %r9, %rax
        addq %rcx, %rax
        vaddpd (%r11, %rax, 8), %ymm8, %ymm9
        vmovupd %ymm9, (%r11, %rax, 8)
        addq $4, %rcx
        decq %rdi
        jnz .P1_jv

.P1_jtail:
        cmpq %r9, %rcx
        jge .P1_kend
        movq %r15, %rax
        imulq %r9, %rax
        addq %rcx, %rax
        vmovsd (%r13, %rax, 8), %xmm8
        vmulsd %xmm15, %xmm8, %xmm8
        movq %r14, %rax
        imulq %r9, %rax
        addq %rcx, %rax
        vaddsd (%r11, %rax, 8), %xmm8, %xmm8
        vmovsd %xmm8, (%r11, %rax, 8)
        incq %rcx
        jmp .P1_jtail

.P1_kend:
        incq %r14
        jmp .P1_i

.P1_done:

        /* ---------- PHASE 2: F = C * D ----------
           CD_ij = sum_k D_kj * C_ik */

        movq 8(%rsp), %r8              /* nj rows of F */
        movq 32(%rsp), %r9             /* nm */
        movq 24(%rsp), %r10            /* nl */
        movq 64(%rsp), %r11            /* F */
        movq 72(%rsp), %r12            /* C */
        movq 80(%rsp), %r13            /* D */

        xorq %r14, %r14
.P2_i:
        cmpq %r8, %r14
        jge .P2_done

        movq %r14, %rax
        imulq %r10, %rax
        leaq (%r11, %rax, 8), %rdi
        movq %r10, %rdx
        shlq $3, %rdx
        xorq %eax, %eax
        movq %rdi, %rcx
        rep stosb

        xorq %r15, %r15
.P2_k:
        cmpq %r9, %r15
        jge .P2_kend

        movq %r14, %rax
        imulq %r9, %rax
        addq %r15, %rax
        vbroadcastsd (%r12, %rax, 8), %ymm15

        xorq %rcx, %rcx
        movq %r10, %rdi
        shrq $2, %rdi
        testq %rdi, %rdi
        jz .P2_jtail
.P2_jv:
        movq %r15, %rax
        imulq %r10, %rax
        addq %rcx, %rax
        vmovupd (%r13, %rax, 8), %ymm8
        vmulpd %ymm15, %ymm8, %ymm8
        movq %r14, %rax
        imulq %r10, %rax
        addq %rcx, %rax
        vaddpd (%r11, %rax, 8), %ymm8, %ymm9
        vmovupd %ymm9, (%r11, %rax, 8)
        addq $4, %rcx
        decq %rdi
        jnz .P2_jv

.P2_jtail:
        cmpq %r10, %rcx
        jge .P2_kend
        movq %r15, %rax
        imulq %r10, %rax
        addq %rcx, %rax
        vmovsd (%r13, %rax, 8), %xmm8
        vmulsd %xmm15, %xmm8, %xmm8
        movq %r14, %rax
        imulq %r10, %rax
        addq %rcx, %rax
        vaddsd (%r11, %rax, 8), %xmm8, %xmm8
        vmovsd %xmm8, (%r11, %rax, 8)
        incq %rcx
        jmp .P2_jtail

.P2_kend:
        incq %r14
        jmp .P2_i

.P2_done:

        /* ---------- PHASE 3: G = E * F ----------
           Kleini: G_ik (k = nl) = sum_j F_kj * E_ij
           result stored in G (i major, k minor, ldc = nl) */

        movq 0(%rsp), %r8              /* ni */
        movq 8(%rsp), %r9              /* nj */
        movq 24(%rsp), %r10            /* nl */
        movq 88(%rsp), %r11            /* G */
        movq 40(%rsp), %r12            /* E */
        movq 64(%rsp), %r13            /* F */

        xorq %r14, %r14
.P3_i:
        cmpq %r8, %r14
        jge .P3_done

        movq %r14, %rax
        imulq %r10, %rax
        leaq (%r11, %rax, 8), %rdi
        movq %r10, %rdx
        shlq $3, %rdx
        xorq %eax, %eax
        movq %rdi, %rcx
        rep stosb

        xorq %r15, %r15
.P3_k:
        cmpq %r9, %r15
        jge .P3_kend

        movq %r14, %rax
        imulq %r9, %rax
        addq %r15, %rax
        vbroadcastsd (%r12, %rax, 8), %ymm15

        xorq %rcx, %rcx
        movq %r10, %rdi
        shrq $2, %rdi
        testq %rdi, %rdi
        jz .P3_jtail
.P3_jv:
        movq %r15, %rax
        imulq %r10, %rax
        addq %rcx, %rax
        vmovupd (%r13, %rax, 8), %ymm8
        vmulpd %ymm15, %ymm8, %ymm8
        movq %r14, %rax
        imulq %r10, %rax
        addq %rcx, %rax
        vaddpd (%r11, %rax, 8), %ymm8, %ymm9
        vmovupd %ymm9, (%r11, %rax, 8)
        addq $4, %rcx
        decq %rdi
        jnz .P3_jv

.P3_jtail:
        cmpq %r10, %rcx
        jge .P3_kend
        movq %r15, %rax
        imulq %r10, %rax
        addq %rcx, %rax
        vmovsd (%r13, %rax, 8), %xmm8
        vmulsd %xmm15, %xmm8, %xmm8
        movq %r14, %rax
        imulq %r10, %rax
        addq %rcx, %rax
        vaddsd (%r11, %rax, 8), %xmm8, %xmm8
        vmovsd %xmm8, (%r11, %rax, 8)
        incq %rcx
        jmp .P3_jtail

.P3_kend:
        incq %r14
        jmp .P3_i

.P3_done:
        vzeroupper
        addq $104, %rsp
        .cfi_def_cfa_offset 56
        popq %r15
        .cfi_def_cfa_offset 48
        popq %r14
        .cfi_def_cfa_offset 40
        popq %r13
        .cfi_def_cfa_offset 32
        popq %r12
        .cfi_def_cfa_offset 24
        popq %rbx
        .cfi_def_cfa_offset 16
        popq %rbp
        .cfi_def_cfa_offset 8
        ret
        .cfi_endproc
        .size mm3, .-mm3

        .section .note.GNU-stack, "", @progbits
