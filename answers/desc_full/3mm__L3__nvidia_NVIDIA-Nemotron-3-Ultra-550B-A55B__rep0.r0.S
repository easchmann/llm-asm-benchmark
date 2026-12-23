/* 
 * mm3 - Matrix multiplication chain: G = (A*B)*(C*D)
 * x86-64 assembly with AVX2, GNU assembler, AT&T syntax.
 * System V calling convention.
 */

#define MATMUL \
    test %rax, %rax; \
    jz 9f; \
    test %rcx, %rcx; \
    jz 9f; \
    test %rdx, %rdx; \
    jz 9f; \
    \
    mov %rsi, %r12;          /* X_row = X_base */ \
    mov %r8,  %r13;          /* Z_row = Z_base */ \
    lea (%rcx, %rcx, 8), %r14;  /* K8 = K*8 (scaled by 8) */ \
    lea (%rdx, %rdx, 8), %r15;  /* N8 = N*8 */ \
    \
1:  /* row_loop */ \
    xor %rbx, %rbx;          /* j = 0 */ \
    \
2:  /* column_loop (4-element chunks) */ \
    mov %rdx, %r10; \
    sub $4, %r10; \
    cmp %rbx, %r10; \
    jg 5f;                   /* if j > N-4, go to remainder */ \
    \
    vxorpd %ymm0, %ymm0, %ymm0; \
    xor %r11, %r11;          /* k = 0 */ \
    mov %rdi, %r10;          /* Y_row = Y_base */ \
    \
3:  /* k_loop */ \
    vmovsd (%r12, %r11, 8), %xmm1; \
    vbroadcastsd %xmm1, %ymm1; \
    vmovupd (%r10, %rbx, 8), %ymm2; \
    vfmadd231pd %ymm1, %ymm2, %ymm0; \
    inc %r11; \
    add %r15, %r10;          /* Y_row += N8 */ \
    cmp %rcx, %r11; \
    jl 3b; \
    \
    vmovupd %ymm0, (%r13, %rbx, 8); \
    add $4, %rbx; \
    jmp 2b; \
    \
5:  /* remainder */ \
    cmp %rdx, %rbx; \
    jge 6f;                  /* no remainder, next row */ \
    \
    vxorpd %xmm0, %xmm0, %xmm0; \
    xor %r11, %r11; \
    mov %rdi, %r10; \
    \
7:  /* rem_k_loop */ \
    vmovsd (%r12, %r11, 8), %xmm1; \
    vmovsd (%r10, %rbx, 8), %xmm2; \
    vmulsd %xmm1, %xmm2, %xmm2; \
    vaddsd %xmm2, %xmm0, %xmm0; \
    inc %r11; \
    add %r15, %r10; \
    cmp %rcx, %r11; \
    jl 7b; \
    \
    vmovsd %xmm0, (%r13, %rbx, 8); \
    inc %rbx; \
    jmp 5b; \
    \
6:  /* next_row */ \
    add %r14, %r12;          /* X_row += K8 */ \
    add %r15, %r13;          /* Z_row += N8 */ \
    dec %rax; \
    jnz 1b; \
    \
9:  /* done */

.globl mm3
.type mm3, @function
mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $96, %rsp            /* space for 12 saved arguments (12*8) */

    /* Save register arguments */
    mov %rdi, -8(%rbp)       /* ni */
    mov %rsi, -16(%rbp)      /* nj */
    mov %rdx, -24(%rbp)      /* nk */
    mov %rcx, -32(%rbp)      /* nl */
    mov %r8,  -40(%rbp)      /* nm */
    mov %r9,  -48(%rbp)      /* E */

    /* Save stack arguments (7th onwards) */
    mov 16(%rbp), %rax       /* A */
    mov %rax, -56(%rbp)
    mov 24(%rbp), %rax       /* B */
    mov %rax, -64(%rbp)
    mov 32(%rbp), %rax       /* F */
    mov %rax, -72(%rbp)
    mov 40(%rbp), %rax       /* C */
    mov %rax, -80(%rbp)
    mov 48(%rbp), %rax       /* D */
    mov %rax, -88(%rbp)
    mov 56(%rbp), %rax       /* G */
    mov %rax, -96(%rbp)

    /* First matmul: E = A * B (ni x nk) * (nk x nj) -> (ni x nj) */
    mov -8(%rbp),  %rax      /* ni */
    mov -24(%rbp), %rcx      /* nk */
    mov -16(%rbp), %rdx      /* nj */
    mov -56(%rbp), %rsi      /* A */
    mov -64(%rbp), %rdi      /* B */
    mov -48(%rbp), %r8       /* E */
    MATMUL

    /* Second matmul: F = C * D (nj x nm) * (nm x nl) -> (nj x nl) */
    mov -16(%rbp), %rax      /* nj */
    mov -40(%rbp), %rcx      /* nm */
    mov -32(%rbp), %rdx      /* nl */
    mov -80(%rbp), %rsi      /* C */
    mov -88(%rbp), %rdi      /* D */
    mov -72(%rbp), %r8       /* F */
    MATMUL

    /* Third matmul: G = E * F (ni x nj) * (nj x nl) -> (ni x nl) */
    mov -8(%rbp),  %rax      /* ni */
    mov -16(%rbp), %rcx      /* nj */
    mov -32(%rbp), %rdx      /* nl */
    mov -48(%rbp), %rsi      /* E */
    mov -72(%rbp), %rdi      /* F */
    mov -96(%rbp), %r8       /* G */
    MATMUL

    /* Cleanup */
    add $96, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mm3, .-mm3
