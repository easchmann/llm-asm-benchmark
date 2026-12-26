/* void jacobi1d(long tsteps, long n, double *A, double *B)
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each time step is two "half-steps": compute B from A, then A from B.
 * Each half-step reads only from the source array and writes only to the
 * destination array, so the two pointers are simply swapped after every
 * half-step. rdi holds 2*tsteps half-steps; after an even number of swaps
 * the pointers are back to their original roles.
 *
 * Registers:
 *   rdi = remaining half-steps
 *   rsi = n (unchanged)
 *   rdx = source pointer, rcx = destination pointer (swapped each half-step)
 *   rax = i
 *   r8  = 1 + ((n-2) & -4): vector loop end
 *   r9  = n - 1: end of interior (elements 1 .. n-2 are written)
 *   ymm2 = 3.0 broadcast to all four lanes
 * All registers used are caller-saved; nothing is saved on the stack.
 */
    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    add     %rdi, %rdi                  /* half-steps = 2 * tsteps */
    mov     %rsi, %r8
    sub     $2, %r8
    and     $-4, %r8
    add     $1, %r8                     /* r8 = 1 + ((n-2) & -4) */
    lea     -1(%rsi), %r9               /* r9 = n - 1 */
    vbroadcastsd .LC3(%rip), %ymm2      /* 3.0 in all lanes */

.Lhalfstep:
    mov     $1, %rax                    /* i = 1 */

    /* Vector part: dst[i..i+3] = (src[i-1..i+2] + src[i..i+3]
     *                            + src[i+1..i+4]) / 3.0
     * Highest read index is n-1, lowest is 0: always in bounds. */
.Lvector:
    cmp     %r8, %rax
    jge     .Lscalar
    vmovupd -8(%rdx,%rax,8), %ymm0      /* src[i-1] .. src[i+2] */
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0 /* + src[i] .. src[i+3] */
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0/* + src[i+1] .. src[i+4] */
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)        /* dst[i] .. dst[i+3] */
    add     $4, %rax
    jmp     .Lvector

    /* Scalar remainder: same operation order as the vector part,
     * so results are identical. */
.Lscalar:
    cmp     %r9, %rax
    jge     .Lswap
    vmovsd  -8(%rdx,%rax,8), %xmm0      /* src[i-1] */
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0 /* + src[i] */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0/* + src[i+1] */
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)        /* dst[i] */
    add     $1, %rax
    jmp     .Lscalar

.Lswap:
    xchg    %rdx, %rcx                  /* destination becomes next source */
    sub     $1, %rdi
    jne     .Lhalfstep

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
