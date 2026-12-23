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
        subq $104, %rsp
        .cfi_def_cfa_offset 152
        .cfi_offset 6, -16
        .cfi_offset 3, -24
        .cfi_offset 12, -32
        .cfi_offset 13, -40
        .cfi_offset 14, -48
        .cfi_offset 15, -56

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
           96:  scratch1
           104: scratch2
        */
        movq %rdi, 0(%rsp)             /* ni */
        movq %rsi, 8(%rsp)             /* nj */
        movq %rdx, 16(%rsp)            /* nk */
        movq %rcx, 24(%rsp)            /* nl */
        movq %r8,  32(%rsp)            /* nm */
        movq %r9,  40(%rsp)            /* E */

        /* Stack args: at 152(%rsp), 160(%rsp), ... */
        movq 152(%rsp), %rax
        movq %rax, 48(%rsp)            /* A */
        movq 160(%rsp), %rax
        movq %rax, 56(%rsp)            /* B */
        movq 168(%rsp), %rax
        movq %rax, 64(%rsp)            /* F */
        movq 176(%rsp), %rax
        movq %rax, 72(%rsp)            /* C */
        movq 184(%rsp), %rax
        movq %rax, 80(%rsp)            /* D */
        movq 192(%rsp), %rax
        movq %rax, 88(%rsp)            /* G */

        /* PHASE 1: E = A * B */
        movq 40(%rsp), %r15            /* E */
        movq 48(%rsp), %r14            /* A */
        movq 56(%rsp), %r13            /* B */
        movq 8(%rsp),  %r12            /* nj */
        movq 16(%rsp), %r10            /* nk */
        
        movq 0(%rsp), %rax             /* ni */
        movq %rax, 96(%rsp)
        movq $0, 104(%rsp)             /* i = 0 */
.P1_loop_i:
        movq 104(%rsp), %rax           /* i */
        cmpq 96(%rsp), %rax
        jge .P1_done
        /* E[i] = 0 for all j, then accumulate */
        xorq %rdi, %rdi
        vxorpd %ymm0, %ymm0, %ymm0
.P1_zero_j:
        cmpq %rdi, %r12
        jle .P1_zero_done
        /* offset = i * nj + j */
        movq 104(%rsp), %rdx
        imulq %r12, %rdx
        addq %rdi, %rdx
        vxorpd %xmm0, %xmm0, %xmm0
        vmovsd %xmm0, (%r15, %rdx, 8)
        incq %rdi
        jmp .P1_zero_j
.P1_zero_done:
        /* k loop */
        xorq %r11, %r11
.P1_loop_k:
        cmpq %r11, %r10
        jle .P1_loop_k_done
        /* Load A[i*nk+k] */
        movq 104(%rsp), %rdx
        imulq %r10, %rdx
        addq %r11, %rdx
        vbroadcastsd 0(%r14, %rdx, 8), %ymm8
        /* Loop j over 4 doubles */
        xorq %rdi, %rdi
.P1_loop_j:
        cmpq %rdi, %r12
        jle .P1_loop_j_done
        /* Check if 4 elements fit */
        movq %r12, %rcx
        subq %rdi, %rcx
        cmpq $4, %rcx
        jl .P1_loop_j_scalar
        /* Vectorized: load B[k*nj+j .. k*nj+j+3] */
        movq %r11, %rdx
        imulq %r12, %rdx
        addq %rdi, %rdx
        vmovupd 0(%r13, %rdx, 8), %ymm9
        vmulpd %ymm9, %ymm8, %ymm9
        /* Load E[i*nj+j .. i*nj+j+3] */
        movq 104(%rsp), %rcx
        imulq %r12, %rcx
        addq %rdi, %rcx
        vaddpd 0(%r15, %rcx, 8), %ymm9, %ymm10
        vmovupd %ymm10, 0(%r15, %rcx, 8)
        addq $4, %rdi
        jmp .P1_loop_j
.P1_loop_j_scalar:
        /* Scalar tail */
        movq %r11, %rdx
        imulq %r12, %rdx
        addq %rdi, %rdx
        vmovsd 0(%r13, %rdx, 8), %xmm9
        vmulsd %xmm9, %xmm8, %xmm9
        movq 104(%rsp), %rcx
        imulq %r12, %rcx
        addq %rdi, %rcx
        vaddsd 0(%r15, %rcx, 8), %xmm9, %xmm10
        vmovsd %xmm10, 0(%r15, %rcx, 8)
        incq %rdi
        jmp .P1_loop_j
.P1_loop_j_done:
        incq %r11
        jmp .P1_loop_k
.P1_loop_k_done:
        incq 104(%rsp)
        jmp .P1_loop_i
.P1_done:
        /* PHASE 2: F = C * D */
        movq 64(%rsp), %r15            /* F */
        movq 72(%rsp), %r14            /* C */
        movq 80(%rsp), %r13            /* D */
        movq 24(%rsp), %r12            /* nl */
        movq 32(%rsp), %r10            /* nm */
        movq 8(%rsp),  %r8             /* nj */
        
        movq %r8, 96(%rsp)             /* row_end = nj */
        movq $0, 104(%rsp)             /* i = 0 */
.P2_loop_i:
        movq 104(%rsp), %rax
        cmpq 96(%rsp), %rax
        jge .P2_done
        /* Zero F row */
        xorq %rdi, %rdi
.P2_zero_j:
        cmpq %rdi, %r12
        jle .P2_zero_done
        movq 104(%rsp), %rdx
        imulq %r12, %rdx
        addq %rdi, %rdx
        vxorpd %xmm0, %xmm0, %xmm0
        vmovsd %xmm0, (%r15, %rdx, 8)
        incq %rdi
        jmp .P2_zero_j
.P2_zero_done:
        /* k loop */
        xorq %r11, %r11
.P2_loop_k:
        cmpq %r11, %r10
        jle .P2_loop_k_done
        /* Compute C[i*nm+k] offset */
        movq 104(%rsp), %rdx
        imulq %r10, %rdx
        addq %r11, %rdx
        vbroadcastsd 0(%r14, %rdx, 8), %ymm8
        /* Loop j */
        xorq %rdi, %rdi
.P2_loop_j:
        cmpq %rdi, %r12
        jle .P2_loop_j_done
        movq %r12, %rcx
        subq %rdi, %rcx
        cmpq $4, %rcx
        jl .P2_loop_j_scalar
        /* Vectorized */
        movq %r11, %rdx
        imulq %r12, %rdx
        addq %rdi, %rdx
        vmovupd 0(%r13, %rdx, 8), %ymm9
        vmulpd %ymm9, %ymm8, %ymm9
        movq 104(%rsp), %rcx
        imulq %r12, %rcx
        addq %rdi, %rcx
        vaddpd 0(%r15, %rcx, 8), %ymm9, %ymm10
        vmovupd %ymm10, 0(%r15, %rcx, 8)
        addq $4, %rdi
        jmp .P2_loop_j
.P2_loop_j_scalar:
        movq %r11, %rdx
        imulq %r12, %rdx
        addq %rdi, %rdx
        vmovsd 0(%r13, %rdx, 8), %xmm9
        vmulsd %xmm9, %xmm8, %xmm9
        movq 104(%rsp), %rcx
        imulq %r12, %rcx
        addq %rdi, %rcx
        vaddsd 0(%r15, %rcx, 8), %xmm9, %xmm10
        vmovsd %xmm10, 0(%r15, %rcx, 8)
        incq %rdi
        jmp .P2_loop_j
.P2_loop_j_done:
        incq %r11
        jmp .P2_loop_k
.P2_loop_k_done:
        incq 104(%rsp)
        jmp .P2_loop_i
.P2_done:
        /* PHASE 3: G = E * F */
        movq 88(%rsp), %r15            /* G */
        movq 40(%rsp), %r14            /* E */
        movq 64(%rsp), %r13            /* F */
        movq 24(%rsp), %r12            /* nl */
        movq 8(%rsp),  %r10            /* nj */
        movq 0(%rsp),  %r8             /* ni */
        
        movq %r8, 96(%rsp)             /* row_end = ni */
        movq $0, 104(%rsp)             /* i = 0 */
.P3_loop_i:
        movq 104(%rsp), %rax
        cmpq 96(%rsp), %rax
        jge .P3_done
        /* Zero G row */
        xorq %rdi, %rdi
.P3_zero_j:
        cmpq %rdi, %r12
        jle .P3_zero_done
        movq 104(%rsp), %rdx
        imulq %r12, %rdx
        addq %rdi, %rdx
        vxorpd %xmm0, %xmm0, %xmm0
        vmovsd %xmm0, (%r15, %rdx, 8)
        incq %rdi
        jmp .P3_zero_j
.P3_zero_done:
        /* k loop */
        xorq %r11, %r11
.P3_loop_k:
        cmpq %r11, %r10
        jle .P3_loop_k_done
        /* Load E[i*nj+k] */
        movq 104(%rsp), %rdx
        imulq %r10, %rdx
        addq %r11, %rdx
        vbroadcastsd 0(%r14, %rdx, 8), %ymm8
        /* Loop j */
        xorq %rdi, %rdi
.P3_loop_j:
        cmpq %rdi, %r12
        jle .P3_loop_j_done
        movq %r12, %rcx
        subq %rdi, %rcx
        cmpq $4, %rcx
        jl .P3_loop_j_scalar
        /* Vectorized */
        movq %r11, %rdx
        imulq %r12, %rdx
        addq %rdi, %rdx
        vmovupd 0(%r13, %rdx, 8), %ymm9
        vmulpd %ymm9, %ymm8, %ymm9
        movq 104(%rsp), %rcx
        imulq %r12, %rcx
        addq %rdi, %rcx
        vaddpd 0(%r15, %rcx, 8), %ymm9, %ymm10
        vmovupd %ymm10, 0(%r15, %rcx, 8)
        addq $4, %rdi
        jmp .P3_loop_j
.P3_loop_j_scalar:
        movq %r11, %rdx
        imulq %r12, %rdx
        addq %rdi, %rdx
        vmovsd 0(%r13, %rdx, 8), %xmm9
        vmulsd %xmm9, %xmm8, %xmm9
        movq 104(%rsp), %rcx
        imulq %r12, %rcx
        addq %rdi, %rcx
        vaddsd 0(%r15, %rcx, 8), %xmm9, %xmm10
        vmovsd %xmm10, 0(%r15, %rcx, 8)
        incq %rdi
        jmp .P3_loop_j
.P3_loop_j_done:
        incq %r11
        jmp .P3_loop_k
.P3_loop_k_done:
        incq 104(%rsp)
        jmp .P3_loop_i
.P3_done:
        vzeroupper
        addq $104, %rsp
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
