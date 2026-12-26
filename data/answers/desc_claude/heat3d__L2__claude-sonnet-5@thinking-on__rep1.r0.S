/* heat3d: 3-D explicit heat equation stencil, tsteps iterations.
 *
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * B = A + 0.125*(6-point stencil of A)   (interior only)
 * A = B + 0.125*(6-point stencil of B)   (interior only)
 * repeated tsteps times.
 *
 * Simplification used:
 *   out[i,j,k] = 0.25*in[i,j,k] + 0.125*(sum of the six face neighbours)
 *
 * Index(i,j,k) = (i*n+j)*n+k  (doubles), byte offset = index*8.
 * Moving i by 1 changes the byte offset by n*n*8  -> stored in %rbx.
 * Moving j by 1 changes the byte offset by n*8    -> stored in %rbp.
 * Moving k by 1 changes the byte offset by 8      -> plain displacement.
 */

    .text
    .globl heat3d
    .type heat3d,@function

/* STEP SRC, DST : one sweep computing DST (interior) from SRC (interior).
 * SRC, DST are %r14 / %r15 (in some order).
 *
 * Register usage inside the macro (all caller-save / scratch w.r.t. the
 * surrounding code):
 *   %rax = delta = DST - SRC   (constant for the whole sweep)
 *   %rcx = i_src  (pointer, persists across i-loop)
 *   %r8  = i_count
 *   %rsi = j_src  (pointer, persists across j-loop)
 *   %r9  = j_count
 *   %rdx = k_src  (pointer, persists across k-loop)
 *   %r10 = k_count
 *   %r11, %rdi = transient temporaries for "minus stride" addresses
 *
 * Constants used, set up once in the caller:
 *   %rbx = n*n*8   (i-stride in bytes)
 *   %rbp = n*8     (j-stride in bytes)
 *   %r13 = n-2     (loop trip count for each dimension)
 *   %ymm14 = 0.25 broadcast, %ymm15 = 0.125 broadcast
 */
    .macro STEP SRC, DST
    mov \DST, %rax
    sub \SRC, %rax               /* rax = delta = DST - SRC */

    lea (\SRC,%rbx,1), %rcx      /* i_src = SRC + n*n*8  (i = 1) */
    mov %r13, %r8                /* i_count = n-2 */
1:
    lea (%rcx,%rbp,1), %rsi      /* j_src = i_src + n*8  (j = 1) */
    mov %r13, %r9                /* j_count = n-2 */
2:
    lea 8(%rsi), %rdx            /* k_src = j_src + 8    (k = 1) */
    mov %r13, %r10               /* k_count = n-2 */
3:
    cmp $4, %r10
    jl 4f

    vmovupd (%rdx), %ymm0              /* center */
    vmovupd (%rdx,%rbx,1), %ymm1       /* i+1 */
    mov %rdx, %r11
    sub %rbx, %r11
    vmovupd (%r11), %ymm2              /* i-1 */
    vmovupd (%rdx,%rbp,1), %ymm3       /* j+1 */
    mov %rdx, %rdi
    sub %rbp, %rdi
    vmovupd (%rdi), %ymm4              /* j-1 */
    vmovupd 8(%rdx), %ymm5             /* k+1 */
    vmovupd -8(%rdx), %ymm6            /* k-1 */

    vaddpd %ymm2, %ymm1, %ymm7
    vaddpd %ymm4, %ymm3, %ymm8
    vaddpd %ymm6, %ymm5, %ymm9
    vaddpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm9, %ymm7, %ymm7         /* ymm7 = sum of six neighbours */

    vmulpd %ymm14, %ymm0, %ymm0        /* 0.25 * center */
    vmulpd %ymm15, %ymm7, %ymm7        /* 0.125 * sum6  */
    vaddpd %ymm7, %ymm0, %ymm0

    vmovupd %ymm0, (%rdx,%rax,1)

    add $32, %rdx
    sub $4, %r10
    jmp 3b

4:
    test %r10, %r10
    jz 6f

5:
    movsd (%rdx), %xmm0
    movsd (%rdx,%rbx,1), %xmm1
    mov %rdx, %r11
    sub %rbx, %r11
    movsd (%r11), %xmm2
    movsd (%rdx,%rbp,1), %xmm3
    mov %rdx, %rdi
    sub %rbp, %rdi
    movsd (%rdi), %xmm4
    movsd 8(%rdx), %xmm5
    movsd -8(%rdx), %xmm6

    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1                 /* xmm1 = sum6 */

    mulsd %xmm14, %xmm0
    mulsd %xmm15, %xmm1
    addsd %xmm1, %xmm0

    movsd %xmm0, (%rdx,%rax,1)

    add $8, %rdx
    dec %r10
    jnz 5b

6:
    add %rbp, %rsi
    dec %r9
    jnz 2b

    add %rbx, %rcx
    dec %r8
    jnz 1b
    .endm

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          /* tsteps */
    mov %rsi, %r13          /* n */
    mov %rdx, %r14          /* A */
    mov %rcx, %r15          /* B */

    mov %r13, %rbx
    imul %r13, %rbx         /* rbx = n*n */
    shl $3, %rbx            /* rbx = n*n*8 */

    mov %r13, %rbp
    shl $3, %rbp            /* rbp = n*8 */

    sub $2, %r13            /* r13 = n-2 (loop trip count) */

    lea .Lc025(%rip), %rax
    vbroadcastsd (%rax), %ymm14
    lea .Lc0125(%rip), %rax
    vbroadcastsd (%rax), %ymm15

.Lts_loop:
    STEP %r14, %r15
    STEP %r15, %r14
    dec %r12
    jnz .Lts_loop

    vzeroupper

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size heat3d,.-heat3d

    .section .rodata
    .align 32
.Lc025:
    .double 0.25
.Lc0125:
    .double 0.125
