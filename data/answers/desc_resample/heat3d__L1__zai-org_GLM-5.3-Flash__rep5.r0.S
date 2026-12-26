/* heat3d.S — 3D 7-point heat stencil, GNU assembler, AT&T syntax, System V x86-64
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * Uses AVX (vmovupd/vaddpd/vmulpd) plus an SSE scalar cleanup path (via
 * AVX-encoded vmovsd/vaddsd/vmulsd) for the head/tail of each row.
 *
 * Stencil algebra:
 *   B[c] = A[c] + 1/8*(A[c+1] - 2A[c] + A[c-1])
 *              + 1/8*(A[c+n] - 2A[c] + A[c-n])
 *              + 1/8*(A[c+n^2] - 2A[c] + A[c-n^2])
 *        = 1/8 * (2*A[c] + A[c-1] + A[c+1] + A[c-n] + A[c+n] + A[c-n^2] + A[c+n^2])
 * (exact, since multiplying/dividing by 8 is a power-of-two scaling)
 */

    .text

/* ---------------- per-pass macro ----------------
 * PASS src, dst :  dst[i][j][k] <- stencil(src) for all interior k;
 *                  loops over interior (i, j) as well.
 * src/dst are pointer registers holding the full arrays.
 */
.macro PASS src, dst
    mov     $1, %r13                    /* i = 1 */
.Li_loop\@:
    mov     $1, %r14                    /* j = 1 */
.Lj_loop\@:
    /* byte offset of first interior center element (k=1) of this row:
     * off = ((i*n + j)*n + 1) * 8 */
    mov     %r13, %rax
    imul    %rsi, %rax                  /* i*n */
    add     %r14, %rax                  /* + j */
    imul    %rsi, %rax                  /* * n */
    mov     %rax, %r15
    shl     $3, %r15
    add     $8, %r15

    mov     \src, %rax
    add     %r15, %rax                  /* rax = p = &src[c], c = base+1 */
    mov     \dst, %r11
    add     %r15, %r11                  /* r11 = q = &dst[c]            */

    /* limit = address of last vectorized start position (k = m-3):
     * p + (m-4)*8   (if m < 4 this is < p, vector loop is skipped) */
    mov     %rbx, %r10                  /* rbx = m = n-2 */
    shl     $3, %r10
    sub     $32, %r10
    add     %rax, %r10

    /* ---- vector body: 4 doubles at a time ---- */
    jmp .Lvecchk\@
.Lvecbody\@:
    vmovupd   (%rax),      %ymm0        /* A[c]      */
    vmovupd   8(%rax),     %ymm1        /* A[c+1]    */
    vmovupd  -8(%rax),     %ymm2        /* A[c-1]    */
    vmovupd   (%rax,%r8),  %ymm3        /* A[c+n]    */
    vmovupd   (%rax,%rbp), %ymm4        /* A[c-n]    */
    vmovupd   (%rax,%r9),  %ymm5        /* A[c+n^2]  */
    vmovupd   (%rax,%r12), %ymm6        /* A[c-n^2]  */
    vaddpd    %ymm2, %ymm1, %ymm1
    vaddpd    %ymm4, %ymm3, %ymm3
    vaddpd    %ymm6, %ymm5, %ymm5
    vaddpd    %ymm3, %ymm1, %ymm1
    vaddpd    %ymm5, %ymm1, %ymm1
    vaddpd    %ymm0, %ymm1, %ymm1      /* + A[c]    */
    vaddpd    %ymm0, %ymm1, %ymm1      /* + A[c] again -> sum6 + 2*center */
    vmulpd    %ymm12, %ymm1, %ymm1     /* * 0.125   */
    vmovupd   %ymm1, (%r11)
    add       $32, %rax
    add       $32, %r11
.Lvecchk\@:
    cmp     %r10, %rax                  /* while (p <= last_vector_start) */
    jbe     .Lvecbody\@

    /* ---- scalar tail: remaining (m & 3) points ---- */
    mov     %rbx, %r10
    and     $3, %r10                    /* tail count = m & 3 */
.Ltail\@:
    test    %r10, %r10
    je      .Lrowdone\@
    vmovsd   (%rax),      %xmm0         /* center */
    vmovsd   8(%rax),     %xmm1
    vmovsd  -8(%rax),     %xmm2
    vmovsd   (%rax,%r8),  %xmm3
    vmovsd   (%rax,%rbp), %xmm4
    vmovsd   (%rax,%r9),  %xmm5
    vmovsd   (%rax,%r12), %xmm6
    vaddsd   %xmm2, %xmm1, %xmm1
    vaddsd   %xmm4, %xmm3, %xmm3
    vaddsd   %xmm6, %xmm5, %xmm5
    vaddsd   %xmm3, %xmm1, %xmm1
    vaddsd   %xmm5, %xmm1, %xmm1
    vaddsd   %xmm0, %xmm1, %xmm1
    vaddsd   %xmm0, %xmm1, %xmm1
    vmulsd   %xmm12, %xmm1, %xmm1
    vmovsd   %xmm1, (%r11)
    add      $8, %rax
    add      $8, %r11
    dec      %r10
    jne      .Ltail\@
.Lrowdone\@:
    inc     %r14
    cmp     %rbx, %r14
    jle     .Lj_loop\@                  /* j <= n-2 */
    inc     %r13
    cmp     %rbx, %r13
    jle     .Li_loop\@                  /* i <= n-2 */
.endm

    .section .rodata
    .align 8
.Lone8th:
    .double 0.125

    .text
    .p2align 4
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Register plan:
     *   rdi = tsteps counter (countdown)
     *   rsi = n
     *   rdx = A
     *   rcx = B
     *   rbx = m = n - 2            (interior extent in each dimension)
     *   r8  =  8*n                 (byte stride, +j direction)
     *   r9  =  8*n*n               (byte stride, +i direction)
     *   rbp = -8*n,  r12 = -8*n*n  (negative strides for indexing)
     *   r10, r11, rax, r15         (kernel scratch: limit, dst ptr, src ptr, offset)
     *   r12, r13, r14, r15         callee-saved, restored at end
     *   ymm12 = 0.125 broadcast constant
     */
    mov     %rsi, %rbx
    sub     $2, %rbx                    /* m = n - 2 */
    mov     %rsi, %r8
    shl     $3, %r8                     /* r8 = 8n */
    mov     %r8, %rbp
    neg     %rbp                        /* rbp = -8n */
    mov     %rsi, %r9
    imul    %rsi, %r9
    shl     $3, %r9                     /* r9 = 8n^2 */
    mov     %r9, %r12
    neg     %r12                        /* r12 = -8n^2 */
    vbroadcastsd .Lone8th(%rip), %ymm12

.Ltime_loop:
    PASS    %rdx, %rcx                  /* B <- stencil(A) */
    PASS    %rcx, %rdx                  /* A <- stencil(B) */
    dec     %rdi
    jne     .Ltime_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size heat3d, .-heat3d
