.section .text
.globl mm3
.type mm3, @function

.macro MATMUL M, K, N, Dst, A, B
    xorq %r8, %r8               /* i = 0 */
.L\@_outer:
    cmpq \M, %r8
    jge .L\@_done

    /* Zero destination row: Dst + i*N */
    movq \Dst, %rdi
    movq %r8, %rax
    imulq \N, %rax
    shlq $3, %rax
    addq %rax, %rdi

    xorq %r11, %r11             /* j = 0 */
    movq \N, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
    cmpq $4, %rcx
    jl .L\@_zero_tail
.L\@_zero_vec:
    vmovupd %ymm0, (%rdi,%r11,8)
    addq $4, %r11
    subq $4, %rcx
    cmpq $4, %rcx
    jge .L\@_zero_vec
.L\@_zero_tail:
    testq %rcx, %rcx
    jle .L\@_zero_done
.L\@_zero_scalar:
    vmovsd %xmm0, (%rdi,%r11,8)
    incq %r11
    decq %rcx
    jnz .L\@_zero_scalar
.L\@_zero_done:

    /* k loop */
    xorq %r9, %r9               /* k = 0 */
.L\@_kloop:
    cmpq \K, %r9
    jge .L\@_next_i

    /* a = A[i*K + k] */
    movq \A, %rsi
    movq %r8, %rax
    imulq \K, %rax
    addq %r9, %rax
    shlq $3, %rax
    addq %rax, %rsi
    vbroadcastsd (%rsi), %ymm0

    /* rowY = B + k*N */
    movq \B, %rsi
    movq %r9, %rax
    imulq \N, %rax
    shlq $3, %rax
    addq %rax, %rsi

    /* j loop */
    xorq %r11, %r11
    movq \N, %rcx
    cmpq $4, %rcx
    jl .L\@_tail
.L\@_vec:
    vmovupd (%rsi,%r11,8), %ymm1
    vmulpd %ymm1, %ymm0, %ymm1
    vmovupd (%rdi,%r11,8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r11,8)
    addq $4, %r11
    subq $4, %rcx
    cmpq $4, %rcx
    jge .L\@_vec
.L\@_tail:
    testq %rcx, %rcx
    jle .L\@_k_next
.L\@_scalar:
    vmovsd (%rsi,%r11,8), %xmm1
    vmovsd (%rdi,%r11,8), %xmm2
    vmulsd %xmm1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi,%r11,8)
    incq %r11
    decq %rcx
    jnz .L\@_scalar

.L\@_k_next:
    incq %r9
    jmp .L\@_kloop

.L\@_next_i:
    incq %r8
    jmp .L\@_outer

.L\@_done:
.endm

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    /* Dimensions */
    movq %rdi, %r12          /* ni */
    movq %rsi, %r13          /* nj */
    movq %rdx, %r14          /* nk */
    movq %rcx, %r15          /* nl */
    movq %r8, %rbx           /* nm */

    /* Save pointers in local stack slots */
    movq %r9, -48(%rbp)      /* E */
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)     /* A */
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)     /* B */
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)     /* F */
    movq 40(%rbp), %rax
    movq %rax, -80(%rbp)     /* C */
    movq 48(%rbp), %rax
    movq %rax, -88(%rbp)     /* D */
    movq 56(%rbp), %rax
    movq %rax, -96(%rbp)     /* G */

    /* E = A * B (ni x nj) */
    MATMUL %r12, %r14, %r13, -48(%rbp), -56(%rbp), -64(%rbp)

    /* F = C * D (nj x nl) */
    MATMUL %r13, %rbx, %r15, -72(%rbp), -80(%rbp), -88(%rbp)

    /* G = E * F (ni x nl) */
    MATMUL %r12, %r13, %r15, -96(%rbp), -48(%rbp), -72(%rbp)

    vzeroupper

    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3

.section .note.GNU-stack,"",@progbits
