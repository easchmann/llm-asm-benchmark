/* x86-64 AT&T syntax, SysV ABI, SSE2/AVX only (no AVX-512) */

.section .rodata
.align 8
const_0125:
    .double 0.125

.section .text
.globl heat3d
.type heat3d, @function

/*
 * DO_PASS SRC, DST
 *
 * SRC, DST are 64-bit registers holding the base pointer (element (0,0,0))
 * of the source and destination n x n x n arrays.
 *
 * Fixed/reserved registers used (set up by caller, not modified here):
 *   r10 = byte offset of element (1,1,1) from element (0,0,0)
 *   r13 = byte stride for i (n*n*8)
 *   r14 = byte stride for j (n*8)
 *   r15 = n - 2  (loop trip count for i, j and k)
 *   ymm14 = broadcast 0.125
 *
 * Scratch registers used internally: rax, rcx, rdx, rsi, rdi, rbp, r11, r12,
 * and stack slots 0(%rsp)/8(%rsp) for the i/j loop counters.
 */
.macro DO_PASS SRC, DST
    lea (\SRC, %r10), %rax      /* i_src -> SRC[1][1][1] */
    lea (\DST, %r10), %rcx      /* i_dst -> DST[1][1][1] */
    mov %r15, 0(%rsp)           /* i_count = n-2 */

1:
    mov %rax, %rdx              /* j_src = i_src */
    mov %rcx, %rsi              /* j_dst = i_dst */
    mov %r15, 8(%rsp)           /* j_count = n-2 */

2:
    mov %rdx, %rdi               /* k_src = j_src */
    mov %rsi, %rbp                /* k_dst = j_dst */
    mov %r15, %r11                /* k_count = n-2 */

3:
    cmp $4, %r11
    jl 4f

    vmovupd (%rdi), %ymm0          /* c */
    vaddpd  %ymm0, %ymm0, %ymm1    /* two_c = c + c */

    vmovupd -8(%rdi), %ymm2        /* left (k-1) */
    vmovupd  8(%rdi), %ymm3        /* right (k+1) */
    vsubpd  %ymm1, %ymm3, %ymm4    /* right - two_c */
    vaddpd  %ymm2, %ymm4, %ymm4    /* term_k */

    mov %rdi, %r12
    sub %r13, %r12
    vmovupd (%r12), %ymm5          /* im (i-1) */
    mov %rdi, %r12
    add %r13, %r12
    vmovupd (%r12), %ymm6          /* ip (i+1) */
    vsubpd  %ymm1, %ymm6, %ymm7    /* ip - two_c */
    vaddpd  %ymm5, %ymm7, %ymm7    /* term_i */

    mov %rdi, %r12
    sub %r14, %r12
    vmovupd (%r12), %ymm8          /* jm (j-1) */
    mov %rdi, %r12
    add %r14, %r12
    vmovupd (%r12), %ymm9          /* jp (j+1) */
    vsubpd  %ymm1, %ymm9, %ymm10   /* jp - two_c */
    vaddpd  %ymm8, %ymm10, %ymm10  /* term_j */

    vmulpd %ymm14, %ymm7, %ymm7    /* t1 = 0.125*term_i */
    vmulpd %ymm14, %ymm10, %ymm10  /* t2 = 0.125*term_j */
    vmulpd %ymm14, %ymm4, %ymm4    /* t3 = 0.125*term_k */

    vaddpd %ymm10, %ymm7, %ymm7    /* t1+t2 */
    vaddpd %ymm4,  %ymm7, %ymm7    /* +t3 */
    vaddpd %ymm0,  %ymm7, %ymm7    /* +c */

    vmovupd %ymm7, (%rbp)

    add $32, %rdi
    add $32, %rbp
    sub $4, %r11
    jmp 3b

4:
    test %r11, %r11
    jz 6f

5:
    movsd (%rdi), %xmm0            /* c */
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm1             /* two_c */

    movsd -8(%rdi), %xmm2          /* left */
    movsd  8(%rdi), %xmm3          /* right */
    subsd %xmm1, %xmm3             /* right - two_c */
    addsd %xmm2, %xmm3             /* term_k */

    mov %rdi, %r12
    sub %r13, %r12
    movsd (%r12), %xmm5            /* im */
    mov %rdi, %r12
    add %r13, %r12
    movsd (%r12), %xmm6            /* ip */
    subsd %xmm1, %xmm6             /* ip - two_c */
    addsd %xmm5, %xmm6             /* term_i */

    mov %rdi, %r12
    sub %r14, %r12
    movsd (%r12), %xmm8            /* jm */
    mov %rdi, %r12
    add %r14, %r12
    movsd (%r12), %xmm9            /* jp */
    subsd %xmm1, %xmm9             /* jp - two_c */
    addsd %xmm8, %xmm9             /* term_j */

    mulsd %xmm14, %xmm6            /* t1 */
    mulsd %xmm14, %xmm9            /* t2 */
    mulsd %xmm14, %xmm3            /* t3 */

    addsd %xmm9, %xmm6             /* t1+t2 */
    addsd %xmm3, %xmm6             /* +t3 */
    addsd %xmm0, %xmm6             /* +c */

    movsd %xmm6, (%rbp)

    add $8, %rdi
    add $8, %rbp
    dec %r11
    jnz 5b

6:
    add %r14, %rdx
    add %r14, %rsi
    decq 8(%rsp)
    jnz 2b

    add %r13, %rax
    add %r13, %rcx
    decq 0(%rsp)
    jnz 1b
.endm

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $16, %rsp

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    mov %rdi, %rbx          /* tsteps */
    mov %rdx, %r8           /* A base */
    mov %rcx, %r9           /* B base */

    mov %rsi, %r13
    imul %rsi, %r13         /* n*n */
    shl $3, %r13            /* r13 = n*n*8 (i-stride, bytes) */

    lea (,%rsi,8), %r14     /* r14 = n*8 (j-stride, bytes) */

    lea -2(%rsi), %r15      /* r15 = n-2 (loop count) */

    lea 8(%r13,%r14), %r10  /* r10 = byte offset of element (1,1,1) */

    vbroadcastsd const_0125(%rip), %ymm14

.Lt_loop:
    DO_PASS %r8, %r9        /* A -> B */
    DO_PASS %r9, %r8        /* B -> A */

    dec %rbx
    jnz .Lt_loop

    vzeroupper

    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.size heat3d, .-heat3d
