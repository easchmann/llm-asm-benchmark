/* 
 * mm3 - Matrix multiplication chain: G = (A*B)*(C*D)
 * x86-64 assembly with AVX2/FMA, GNU assembler, AT&T syntax.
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
    lea (,%rcx,8), %r14;     /* K8 = K*8 */ \
    lea (,%rdx,8), %r15;     /* N8 = N*8 */ \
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

    /* Save register arguments (offsets -48 to -88 relative to rbp) */
    mov %rdi, -48(%rbp)      /* ni */
    mov %rsi, -56(%rbp)      /* nj */
    mov %rdx, -64(%rbp)      /* nk */
    mov %rcx, -72(%rbp)      /* nl */
    mov %r8,  -80(%rbp)      /* nm */
    mov %r9,  -88(%rbp)      /* E */

    /* Save stack arguments (offsets -96 to -136 relative to rbp) */
    mov 16(%rbp), %rax       /* A */
    mov %rax, -96(%rbp)
    mov 24(%rbp), %rax       /* B */
    mov %rax, -104(%rbp)
    mov 32(%rbp), %rax       /* F */
    mov %rax, -112(%rbp)
    mov 40(%rbp), %rax       /* C */
    mov %rax, -120(%rbp)
    mov 48(%rbp), %rax       /* D */
    mov %rax, -128(%rbp)
    mov 56(%rbp), %rax       /* G */
    mov %rax, -136(%rbp)

    /* First matmul: E = A * B (ni x nk) * (nk x nj) -> (ni x nj) */
    mov -48(%rbp), %rax      /* ni */
    mov -64(%rbp), %rcx      /* nk */
    mov -56(%rbp), %rdx      /* nj */
    mov -96(%rbp), %rsi      /* A */
    mov -104(%rbp), %rdi     /* B */
    mov -88(%rbp), %r8       /* E */
    MATMUL

    /* Second matmul: F = C * D (nj x nm) * (nm x nl) -> (nj x nl) */
    mov -56(%rbp), %rax      /* nj */
    mov -80(%rbp), %rcx      /* nm */
    mov -72(%rbp), %rdx      /* nl */
    mov -120(%rbp), %rsi     /* C */
    mov -128(%rbp), %rdi     /* D */
    mov -112(%rbp), %r8      /* F */
    MATMUL

    /* Third matmul: G = E * F (ni x nj) * (nj x nl) -> (ni x nl) */
    mov -48(%rbp), %rax      /* ni */
    mov -56(%rbp), %rcx      /* nj */
    mov -72(%rbp), %rdx      /* nl */
    mov -88(%rbp), %rsi      /* E */
    mov -112(%rbp), %rdi     /* F */
    mov -136(%rbp), %r8      /* G */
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
