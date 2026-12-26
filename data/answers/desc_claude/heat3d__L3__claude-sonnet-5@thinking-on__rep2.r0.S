/* heat3d.S -- x86-64 AVX/AVX2 implementation
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * A, B : n x n x n arrays, index (i,j,k) -> ((i*n+j)*n+k)
 *
 * SysV AMD64 calling convention:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

        .text

/* ---------------------------------------------------------------
 * STENCIL SRC, DST
 *
 * Applies one full stencil sweep reading from SRC and writing the
 * updated interior values into DST.  SRC and DST must be register
 * operands (e.g. %rbx, %rbp) and must not be clobbered elsewhere.
 *
 * Persistent registers used (must be set up by caller, untouched
 * by this macro):
 *   r12 = n*8            (n1b)
 *   r13 = n*n*8          (n2b)
 *   r14 = (n-2)*n1b      (rowSpan)
 *   r15 = (n-2)*8        (kSpan)
 *   ymm14 = 0.125 (broadcast)
 *   ymm15 = 6.0   (broadcast)
 *
 * Local (clobbered) registers: rax, rcx, rdx, rsi, rdi, r8, r10, r11
 * --------------------------------------------------------------- */
.macro STENCIL SRC, DST
    mov \DST, %rcx
    sub \SRC, %rcx                 /* rcx = D = DST - SRC            */

    lea (\SRC,%r13,1), %rdx
    add %r12, %rdx                 /* rdx = i_base_src (i=1,j=1,k=0) */

    mov %r13, %rax                 /* rax = n2b                      */
    mov %r15, %r8
    shr $3, %r8                    /* r8  = n-2 (L)                  */
    imul %r8, %rax                 /* rax = n2b*(n-2)                */
    add %rdx, %rax                 /* rax = end_i                    */
    mov %rax, %rsi                 /* rsi = end_i                    */

.Li_loop\@:
    cmp %rsi, %rdx
    jae .Li_done\@

    mov %rdx, %rdi                 /* rdi = j_ptr_src (j=1,k=0)      */
    lea (%rdi,%r14,1), %r8         /* r8  = end_j                    */

.Lj_loop\@:
    cmp %r8, %rdi
    jae .Lj_done\@

    lea 8(%rdi), %r10              /* r10 = k_ptr_src (k=1)          */
    lea (%r10,%r15,1), %r11        /* r11 = end_k                    */

.Lk_vec\@:
    lea 32(%r10), %rax
    cmp %r11, %rax
    ja .Lk_scalar\@

    vmovupd (%r10), %ymm0          /* center                         */

    mov %r10, %rax
    sub %r13, %rax
    vmovupd (%rax), %ymm1          /* i-1                            */

    mov %r10, %rax
    add %r13, %rax
    vmovupd (%rax), %ymm2          /* i+1                            */

    mov %r10, %rax
    sub %r12, %rax
    vmovupd (%rax), %ymm3          /* j-1                            */

    mov %r10, %rax
    add %r12, %rax
    vmovupd (%rax), %ymm4          /* j+1                            */

    vmovupd -8(%r10), %ymm5        /* k-1                            */
    vmovupd 8(%r10), %ymm6         /* k+1                            */

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1      /* ymm1 = sum of 6 neighbours     */

    vmulpd %ymm15, %ymm0, %ymm2     /* ymm2 = 6*center                */
    vsubpd %ymm2, %ymm1, %ymm1       /* ymm1 = neighbours - 6*center   */
    vmulpd %ymm14, %ymm1, %ymm1       /* ymm1 *= 0.125                  */
    vaddpd %ymm1, %ymm0, %ymm0         /* ymm0 = center + delta          */

    lea (%r10,%rcx,1), %rax
    vmovupd %ymm0, (%rax)

    add $32, %r10
    jmp .Lk_vec\@

.Lk_scalar\@:
    cmp %r11, %r10
    jae .Lk_done\@

    vmovsd (%r10), %xmm0

    mov %r10, %rax
    sub %r13, %rax
    vmovsd (%rax), %xmm1

    mov %r10, %rax
    add %r13, %rax
    vmovsd (%rax), %xmm2

    mov %r10, %rax
    sub %r12, %rax
    vmovsd (%rax), %xmm3

    mov %r10, %rax
    add %r12, %rax
    vmovsd (%rax), %xmm4

    vmovsd -8(%r10), %xmm5
    vmovsd 8(%r10), %xmm6

    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1

    vmulsd %xmm15, %xmm0, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vmulsd %xmm14, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    lea (%r10,%rcx,1), %rax
    vmovsd %xmm0, (%rax)

    add $8, %r10
    jmp .Lk_scalar\@

.Lk_done\@:
    add %r12, %rdi
    jmp .Lj_loop\@

.Lj_done\@:
    add %r13, %rdx
    jmp .Li_loop\@

.Li_done\@:
.endm

        .globl heat3d
        .type heat3d, @function
heat3d:
        push %rbx
        push %rbp
        push %r12
        push %r13
        push %r14
        push %r15

        mov %rdi, %r9           /* r9  = tsteps                     */
        mov %rdx, %rbx          /* rbx = A                          */
        mov %rcx, %rbp          /* rbp = B                          */

        mov %rsi, %r12
        shl $3, %r12            /* r12 = n*8   (n1b)                */

        mov %rsi, %r13
        imul %r12, %r13         /* r13 = n*n*8 (n2b)                */

        lea -2(%rsi), %rax      /* rax = n-2                        */
        mov %rax, %r14
        imul %r12, %r14         /* r14 = (n-2)*n1b (rowSpan)        */
        mov %rax, %r15
        shl $3, %r15             /* r15 = (n-2)*8   (kSpan)          */

        vbroadcastsd c0125(%rip), %ymm14
        vbroadcastsd c6(%rip), %ymm15

.Ltstep_loop:
        test %r9, %r9
        jz .Ltstep_done

        STENCIL %rbx, %rbp      /* A -> B */
        STENCIL %rbp, %rbx      /* B -> A */

        dec %r9
        jmp .Ltstep_loop

.Ltstep_done:
        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbp
        pop %rbx
        ret
        .size heat3d, .-heat3d

        .section .rodata
        .align 8
c0125:
        .double 0.125
c6:
        .double 6.0
