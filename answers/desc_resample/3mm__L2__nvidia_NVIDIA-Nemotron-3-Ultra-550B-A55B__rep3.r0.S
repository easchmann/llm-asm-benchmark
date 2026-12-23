/* mm3.S - Matrix multiplication G = (A*B)*(C*D) using AVX2
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 */

#define MATMUL(M_reg, N_reg) \
    xor %rax, %rax; \
    loop_i_\@: \
        cmp M_reg, %rax; \
        jge done_i_\@; \
        xor %rdx, %rdx; \
        loop_j_\@: \
            mov N_reg, %r9; \
            sub %rdx, %r9; \
            cmp $4, %r9; \
            jl remainder_j_\@; \
            vxorpd %ymm0, %ymm0, %ymm0; \
            xor %rcx, %rcx; \
            mov %rbp, %rdi; \
            loop_k_\@: \
                cmp %r10, %rcx; \
                jge done_k_\@; \
                vmovsd (%rsi, %rcx, 8), %xmm1; \
                vbroadcastsd %xmm1, %ymm1; \
                vmovupd (%rdi, %rdx, 8), %ymm2; \
                vmulpd %ymm1, %ymm2, %ymm1; \
                vaddpd %ymm1, %ymm0, %ymm0; \
                inc %rcx; \
                add %r11, %rdi; \
                jmp loop_k_\@; \
            done_k_\@: \
            vmovupd %ymm0, (%r8, %rdx, 8); \
            add $4, %rdx; \
            jmp loop_j_\@; \
        remainder_j_\@: \
            mov %rdx, %r9; \
            rem_j_loop_\@: \
                cmp N_reg, %r9; \
                jge rem_j_done_\@; \
                vxorpd %xmm0, %xmm0, %xmm0; \
                xor %rcx, %rcx; \
                mov %rbp, %rdi; \
                rem_k_loop_\@: \
                    cmp %r10, %rcx; \
                    jge rem_k_done_\@; \
                    vmovsd (%rsi, %rcx, 8), %xmm1; \
                    vmovsd (%rdi, %r9, 8), %xmm2; \
                    vmulsd %xmm1, %xmm2, %xmm2; \
                    vaddsd %xmm2, %xmm0, %xmm0; \
                    inc %rcx; \
                    add %r11, %rdi; \
                    jmp rem_k_loop_\@; \
                rem_k_done_\@: \
                vmovsd %xmm0, (%r8, %r9, 8); \
                inc %r9; \
                jmp rem_j_loop_\@; \
            rem_j_done_\@: \
        inc %rax; \
        add %rbx, %rsi; \
        add %r11, %r8; \
        jmp loop_i_\@; \
    done_i_\@:

.text
.globl mm3
.type mm3, @function
mm3:
    /* Prologue: save callee-saved registers */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp                  /* space for nk and nm */

    /* Store nk and nm from incoming registers */
    mov %rdx, (%rsp)               /* nk */
    mov %r8, 8(%rsp)               /* nm */

    /* Preserve dimensions needed later */
    mov %rdi, %r12                 /* ni */
    mov %rsi, %r13                 /* nj */
    mov %rcx, %r14                 /* nl */
    mov %r9, %r15                  /* E */

    /* Load A and B from stack (first two stack arguments) */
    mov 72(%rsp), %rbx             /* A */
    mov 80(%rsp), %rbp             /* B */

    /* ---------- First matmul: E = A * B (ni x nk * nk x nj) ---------- */
    mov (%rsp), %r10               /* K = nk */
    mov %r10, %rbx
    shl $3, %rbx                   /* K8 = nk*8 */
    mov %r13, %r11
    shl $3, %r11                   /* N8 = nj*8 */
    mov %rbx, %rsi                 /* A_row = A (rbx held A, now move to rsi) */
    /* rbx now free, will hold K8 */
    mov %r10, %rbx
    shl $3, %rbx                   /* rbx = K8 */
    mov %r15, %r8                  /* C_row = E */
    MATMUL(%r12, %r13)             /* M=ni, N=nj */

    /* Save F pointer for later use (overwrite nk slot) */
    mov 88(%rsp), %rax             /* F */
    mov %rax, (%rsp)               /* store F at rsp */

    /* ---------- Second matmul: F = C * D (nj x nm * nm x nl) ---------- */
    mov 8(%rsp), %r10              /* K = nm */
    mov %r10, %rbx
    shl $3, %rbx                   /* K8 = nm*8 */
    mov %r14, %r11
    shl $3, %r11                   /* N8 = nl*8 */
    mov 96(%rsp), %rsi             /* A_row = C */
    mov 104(%rsp), %rbp            /* B_ptr = D */
    mov (%rsp), %r8                /* C_row = F */
    MATMUL(%r13, %r14)             /* M=nj, N=nl */

    /* ---------- Third matmul: G = E * F (ni x nj * nj x nl) ---------- */
    mov %r13, %r10                 /* K = nj */
    mov %r10, %rbx
    shl $3, %rbx                   /* K8 = nj*8 */
    mov %r14, %r11
    shl $3, %r11                   /* N8 = nl*8 */
    mov %r15, %rsi                 /* A_row = E */
    mov (%rsp), %rbp               /* B_ptr = F */
    mov 112(%rsp), %r8             /* C_row = G */
    MATMUL(%r12, %r14)             /* M=ni, N=nl */

    /* Epilogue: restore registers and return */
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size mm3, .-mm3
