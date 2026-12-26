/* jacobi2d: 2-D 5-point Jacobi stencil, AVX implementation
 *
 *   void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Addition order inside the stencil is kept identical to the reference
 * ( c[j] + c[j-1] + c[j+1] + down[j] + up[j] ) * 0.2
 * so results are bit-for-bit identical to the scalar C code.
 */

        .section .rodata
        .align 8
.LC_fifth:
        .quad   0x3FC999999999999A      /* 0.2 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

/* ---------------------------------------------------------------------------
 * One full sweep:  dst[i][j] = 0.2*(src[i][j]+src[i][j-1]+src[i][j+1]
 *                                   +src[i+1][j]+src[i-1][j])
 * for 1 <= i,j <= n-2.
 *
 * Inputs : r14 = src base, r15 = dst base
 *          rbx = n*8 (row stride in bytes), rbp = n-2 (interior count),
 *          rsi = n,  ymm15 = {0.2,0.2,0.2,0.2}
 * Clobbers: rax, r8, r9, r10, r11, r12, r13, ymm0, ymm1
 * -------------------------------------------------------------------------*/
        .macro  SWEEP
        mov     %rsi, %r12              /* row counter = n-2 */
        sub     $2, %r12
        lea     (%r14,%rbx), %r9        /* r9  = &src[1][0]  (current row) */
        lea     (%r15,%rbx), %r13       /* r13 = &dst[1][0]                */
.Lrow\@:
        lea     (%r9,%rbx), %r11        /* r11 = row i+1 of src */
        mov     %r9, %r10
        sub     %rbx, %r10              /* r10 = row i-1 of src */
        mov     %rbp, %r8               /* remaining elements  */
        mov     $8, %rax                /* byte offset of j = 1 */

        cmp     $8, %r8
        jl      .Lv4\@
        .align 16
.Lv8\@:
        vmovupd (%r9,%rax), %ymm0
        vmovupd 32(%r9,%rax), %ymm1
        vaddpd  -8(%r9,%rax), %ymm0, %ymm0
        vaddpd  24(%r9,%rax), %ymm1, %ymm1
        vaddpd  8(%r9,%rax), %ymm0, %ymm0
        vaddpd  40(%r9,%rax), %ymm1, %ymm1
        vaddpd  (%r11,%rax), %ymm0, %ymm0
        vaddpd  32(%r11,%rax), %ymm1, %ymm1
        vaddpd  (%r10,%rax), %ymm0, %ymm0
        vaddpd  32(%r10,%rax), %ymm1, %ymm1
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm0, (%r13,%rax)
        vmovupd %ymm1, 32(%r13,%rax)
        add     $64, %rax
        sub     $8, %r8
        cmp     $8, %r8
        jge     .Lv8\@

.Lv4\@:
        cmp     $4, %r8
        jl      .Ltail\@
        vmovupd (%r9,%rax), %ymm0
        vaddpd  -8(%r9,%rax), %ymm0, %ymm0
        vaddpd  8(%r9,%rax), %ymm0, %ymm0
        vaddpd  (%r11,%rax), %ymm0, %ymm0
        vaddpd  (%r10,%rax), %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r13,%rax)
        add     $32, %rax
        sub     $4, %r8

.Ltail\@:
        test    %r8, %r8
        jle     .Lnextrow\@
.Lscalar\@:
        vmovsd  (%r9,%rax), %xmm0
        vaddsd  -8(%r9,%rax), %xmm0, %xmm0
        vaddsd  8(%r9,%rax), %xmm0, %xmm0
        vaddsd  (%r11,%rax), %xmm0, %xmm0
        vaddsd  (%r10,%rax), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rax)
        add     $8, %rax
        dec     %r8
        jnz     .Lscalar\@

.Lnextrow\@:
        add     %rbx, %r9
        add     %rbx, %r13
        dec     %r12
        jnz     .Lrow\@
        .endm

/* -------------------------------------------------------------------------*/
jacobi2d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi              /* tsteps <= 0 -> nothing to do */
        jle     .Ldone
        cmp     $3, %rsi                /* n < 3 -> no interior points  */
        jl      .Ldone

        lea     0(,%rsi,8), %rbx        /* rbx = n*8  (row stride)      */
        mov     %rsi, %rbp
        sub     $2, %rbp                /* rbp = n-2  (interior count)  */

        vbroadcastsd .LC_fifth(%rip), %ymm15

.Ltloop:
        /* B <- stencil(A) */
        mov     %rdx, %r14
        mov     %rcx, %r15
        SWEEP

        /* A <- stencil(B) */
        mov     %rcx, %r14
        mov     %rdx, %r15
        SWEEP

        dec     %rdi
        jnz     .Ltloop

        vzeroupper
.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d
        .section .note.GNU-stack,"",@progbits
