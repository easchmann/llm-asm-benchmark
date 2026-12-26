/* heat3d.S - 3D heat equation stencil with AVX2 */
/* void heat3d(long tsteps, long n, double *A, double *B) */

.section .rodata
.align 32
const_0_125:
    .double 0.125
const_0_25:
    .double 0.25

.section .text
.globl heat3d
.type heat3d, @function
heat3d:
    /* Save callee-saved registers */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* Arguments:
       %rdi = tsteps
       %rsi = n
       %rdx = A
       %rcx = B
    */
    mov %rdi, %rbx          /* tsteps */
    mov %rsi, %rbp          /* n */
    mov %rdx, %r12          /* A (src base for first kernel) */
    mov %rcx, %r13          /* B (dst base for first kernel) */

    /* Compute strides in bytes:
       stride_j = n * 8
       stride_i = n * n * 8
    */
    mov %rbp, %rax
    shl $3, %rax            /* n * 8 */
    mov %rax, %r15          /* stride_j_bytes */

    mov %rbp, %rax
    imul %rbp, %rax         /* n * n */
    shl $3, %rax            /* n * n * 8 */
    mov %rax, %r14          /* stride_i_bytes */

    /* Load constants into YMM14 (0.125) and YMM15 (0.25) */
    vmovsd const_0_125(%rip), %xmm14
    vbroadcastsd %xmm14, %ymm14
    vmovsd const_0_25(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

/* ================================================================
 * Macro for one stencil update: reads from %r12, writes to %r13
 * Uses %r14 = stride_i_bytes, %r15 = stride_j_bytes, %rbp = n
 * Clobbers: %rax, %rcx, %rdx, %r8, %r9, %r10, %r11, %rsi, %rdi,
 *           %ymm0-%ymm6, %ymm14, %ymm15, flags.
 * ================================================================ */
.macro STENCIL_KERNEL
.i_loop\@:
    /* Initialize j loop */
    mov %rbp, %r11
    sub $2, %r11              /* j_counter = n-2 */
    mov %r15, %rdi            /* j_offset = stride_j_bytes (j=1) */

.j_loop\@:
    /* Save loop counters and offsets that we will overwrite in k-loop */
    push %r10                 /* save i_counter */
    push %r11                 /* save j_counter */
    push %rsi                 /* save i_offset */
    push %rdi                 /* save j_offset */

    /* Compute plane pointers for source array (%r12) */
    lea (%r12,%rsi,1), %r8
    add %rdi, %r8             /* %r8 = center_plane = src + i_offset + j_offset */

    lea (%r8,%r15,1), %r9     /* %r9 = jplus1_plane */

    mov %r8, %r10
    sub %r15, %r10            /* %r10 = jminus1_plane */

    lea (%r8,%r14,1), %r11    /* %r11 = iplus1_plane */

    mov %r8, %rax
    sub %r14, %rax            /* %rax = iminus1_plane */

    /* Destination plane */
    lea (%r13,%rsi,1), %rdx
    add %rdi, %rdx            /* %rdx = dst_plane */

    /* k loop: vectorized then scalar */
    mov $1, %rcx              /* k = 1 */
    lea -5(%rbp), %rsi        /* vector_limit = n-5 */
    lea -2(%rbp), %rdi        /* scalar_limit = n-2 */

.vector_loop\@:
    cmp %rsi, %rcx
    jg .vector_done\@

    /* Load 7 vectors (4 doubles each) */
    vmovupd (%r8,%rcx,8), %ymm0           /* center[k]   */
    vmovupd 8(%r8,%rcx,8), %ymm1          /* center[k+1] */
    vmovupd -8(%r8,%rcx,8), %ymm2         /* center[k-1] */
    vmovupd (%r9,%rcx,8), %ymm3           /* jplus1[k]   */
    vmovupd (%r10,%rcx,8), %ymm4          /* jminus1[k]  */
    vmovupd (%r11,%rcx,8), %ymm5          /* iplus1[k]   */
    vmovupd (%rax,%rcx,8), %ymm6          /* iminus1[k]  */

    /* neighbors_sum = jplus1 + jminus1 + iplus1 + iminus1 + center[k+1] + center[k-1] */
    vaddpd %ymm4, %ymm3
    vaddpd %ymm6, %ymm5
    vaddpd %ymm5, %ymm3
    vaddpd %ymm2, %ymm1
    vaddpd %ymm1, %ymm3

    /* Multiply by 0.125 */
    vmulpd %ymm14, %ymm3

    /* center * 0.25 */
    vmulpd %ymm15, %ymm0

    /* new = center*0.25 + neighbors_sum*0.125 */
    vaddpd %ymm3, %ymm0

    /* Store result */
    vmovupd %ymm0, (%rdx,%rcx,8)

    add $4, %rcx
    jmp .vector_loop\@

.vector_done\@:

.scalar_loop\@:
    cmp %rdi, %rcx
    jg .scalar_done\@

    /* Scalar loads */
    vmovsd (%r8,%rcx,8), %xmm0
    vmovsd 8(%r8,%rcx,8), %xmm1
    vmovsd -8(%r8,%rcx,8), %xmm2
    vmovsd (%r9,%rcx,8), %xmm3
    vmovsd (%r10,%rcx,8), %xmm4
    vmovsd (%r11,%rcx,8), %xmm5
    vmovsd (%rax,%rcx,8), %xmm6

    /* neighbors_sum = center[k+1] + center[k-1] + jplus1 + jminus1 + iplus1 + iminus1 */
    vaddsd %xmm2, %xmm1
    vaddsd %xmm4, %xmm3
    vaddsd %xmm6, %xmm5
    vaddsd %xmm3, %xmm1
    vaddsd %xmm5, %xmm1

    /* Multiply by 0.125 */
    vmulsd %xmm14, %xmm1

    /* center * 0.25 */
    vmulsd %xmm15, %xmm0

    /* Add */
    vaddsd %xmm1, %xmm0

    /* Store */
    vmovsd %xmm0, (%rdx,%rcx,8)

    inc %rcx
    jmp .scalar_loop\@

.scalar_done\@:
    /* Restore saved registers */
    pop %rdi
    pop %rsi
    pop %r11
    pop %r10

    /* Next j */
    add %r15, %rdi            /* j_offset += stride_j_bytes */
    dec %r11
    jnz .j_loop\@

    /* Next i */
    add %r14, %rsi            /* i_offset += stride_i_bytes */
    dec %r10
    jnz .i_loop\@
.endm

/* ================================================================
 * Main time-step loop
 * ================================================================ */
.tsteps_loop:
    /* First kernel: A -> B */
    mov %rbp, %r10
    sub $2, %r10              /* i_counter = n-2 */
    mov %r14, %rsi            /* i_offset = stride_i_bytes */
    STENCIL_KERNEL

    /* Swap src and dst for second kernel */
    xchg %r12, %r13

    /* Second kernel: B -> A */
    mov %rbp, %r10
    sub $2, %r10
    mov %r14, %rsi
    STENCIL_KERNEL

    /* Swap back to original for next tstep */
    xchg %r12, %r13

    dec %rbx
    jnz .tsteps_loop

/* Restore callee-saved registers and return */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size heat3d, .-heat3d
