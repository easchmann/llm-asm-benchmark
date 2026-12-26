/*
 * heat3d: 7-point 3D heat stencil, A -> B -> A per timestep.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Strategy: run 2*tsteps passes of "dst = 0.125*(2*c + sum of 6 neighbors)"
 * over the interior [1, n-2]^3.  rbx holds the source base pointer, r15
 * holds (dst - src) as a byte delta used as the store index; swapping
 * arrays between passes is rbx += r15, r15 = -r15.
 * AVX 4-wide kernel with unaligned accesses; scalar tail of 0..3 per row.
 */
    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    %rbx
    push    %rbp
    push    %r13
    push    %r14
    push    %r15

    mov     %rdx, %rbx              /* rbx = src = A               */
    sub     %rdx, %rcx              /* rcx = B - A (bytes)         */
    mov     %rcx, %r15              /* r15 = dst - src             */
    add     %rdi, %rdi              /* rdi = 2*tsteps (pass count) */
    jz      .Ldone                  /* contract says tsteps >= 1   */


    lea     (,%rsi,8), %r8          /* r8  =  8*n     (j stride)   */
    mov     %rsi, %rax
    imul    %rsi, %rax              /* rax = n*n                   */
    lea     (,%rax,8), %r9          /* r9  =  8*n*n   (i stride)   */
    mov     %r8, %r10
    neg     %r10                    /* r10 = -8*n                  */
    mov     %r9, %r11
    neg     %r11                    /* r11 = -8*n*n                */

    vbroadcastsd .LC0(%rip), %ymm7  /* 0.125 in all four lanes     */

.Lpass_loop:
    lea     (%rbx,%r9), %rbp        /* rbp = &src(i=1 plane)       */
    lea     -2(%rsi), %r13          /* i loop count = n-2          */
.Li_loop:
    lea     (%rbp,%r8), %rax        /* rax = &src(i, j=1, k=0)     */
    lea     -2(%rsi), %r14          /* j loop count = n-2          */
.Lj_loop:
    lea     8(%rax), %rcx           /* rcx = &src(i, j, k=1)       */

    /* vector loop: valid while rcx <= rowEnd - 32 */
    lea     -40(%rax,%r8), %rdx
    cmp     %rdx, %rcx
    ja      .Lscalar_entry
.Lvec_loop:
    vmovupd (%rcx), %ymm0           /* center          (i, j, k)   */
    vmovupd -8(%rcx), %ymm1         /* (i, j, k-1)                 */
    vmovupd 8(%rcx), %ymm2          /* (i, j, k+1)                 */
    vmovupd (%rcx,%r10), %ymm3      /* (i, j-1, k)                 */
    vmovupd (%rcx,%r8), %ymm4       /* (i, j+1, k)                 */
    vmovupd (%rcx,%r11), %ymm5      /* (i-1, j, k)                 */
    vmovupd (%rcx,%r9), %ymm6       /* (i+1, j, k)                 */
    vaddpd  %ymm1, %ymm2, %ymm1     /* k-1 + k+1                   */
    vaddpd  %ymm3, %ymm4, %ymm3     /* j-1 + j+1                   */
    vaddpd  %ymm5, %ymm6, %ymm5     /* i-1 + i+1                   */
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1     /* sum of 6 neighbors          */
    vaddpd  %ymm0, %ymm0, %ymm0     /* 2*center                    */
    vaddpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm7, %ymm1, %ymm1     /* * 0.125                     */
    vmovupd %ymm1, (%rcx,%r15)      /* store to dst(i, j, k..k+3)  */
    add     $32, %rcx
    cmp     %rdx, %rcx
    jbe     .Lvec_loop

.Lscalar_entry:
    /* scalar tail: 0..3 elements, while rcx < rowEnd */
    lea     -8(%rax,%r8), %rdx
    cmp     %rdx, %rcx
    jae     .Lrow_done
.Lscal_loop:
    vmovsd  (%rcx), %xmm0
    vmovsd  -8(%rcx), %xmm1
    vmovsd  8(%rcx), %xmm2
    vmovsd  (%rcx,%r10), %xmm3
    vmovsd  (%rcx,%r8), %xmm4
    vmovsd  (%rcx,%r11), %xmm5
    vmovsd  (%rcx,%r9), %xmm6
    vaddsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm5, %xmm6, %xmm5
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%r15)
    add     $8, %rcx
    cmp     %rdx, %rcx
    jb      .Lscal_loop

.Lrow_done:
    add     %r8, %rax               /* next j row                  */
    sub     $1, %r14
    jnz     .Lj_loop
    add     %r9, %rbp               /* next i plane                */
    sub     $1, %r13
    jnz     .Li_loop

    add     %r15, %rbx              /* swap src/dst                */
    neg     %r15
    sub     $1, %rdi
    jnz     .Lpass_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %rbp
    pop     %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
