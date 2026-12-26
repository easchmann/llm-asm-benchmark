/* jacobi1d: void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * for t in [0, tsteps):
 *   for i in [1, n-2]: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
 *   for i in [1, n-2]: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
 *
 * AVX2 implementation: 4 doubles per vector iteration, scalar cleanup.
 * Uses true division by 3.0 so results match the scalar reference exactly.
 */
        .section .rodata
        .align 32
.Lthree:
        .double 3.0, 3.0, 3.0, 3.0

        .section .text
        .globl jacobi1d
        .type  jacobi1d, @function
jacobi1d:
        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        push  %rbp
        push  %rbx
        push  %r12
        push  %r13
        push  %r14
        push  %r15
        sub   $8, %rsp

        /* ymm4 = {3.0 x4}, xmm5 = 3.0 (for scalar cleanup) */
        vmovupd .Lthree(%rip), %ymm4
        vmovsd  .Lthree(%rip), %xmm5

        lea   -2(%rsi), %r8          /* r8  = m = n-2 (number of interior elements) */
        mov   %r8, %rax
        shr   $2, %rax
        mov   %rax, %r9              /* r9  = km = m / 4  (vector block count)     */
        lea   (,%r9,4), %r10
        inc   %r10                    /* r10 = 4*km + 1  (first scalar-rem index)   */

.Ltstep:
        /* ---------- pass 1: A -> B ---------- */
        lea   8(%rdx), %r12           /* r12 = A + 1  (source)  */
        lea   8(%rcx), %r13           /* r13 = B + 1  (destination) */
        xor   %eax, %eax              /* rax = element offset within interior (0-based) */
        mov   %r9, %rbx
        test  %rbx, %rbx
        je    .Lvdone1
.Lv1:
        vmovupd -8(%r12,%rax,8), %ymm0   /* A[i-1 .. i+2] */
        vmovupd  (%r12,%rax,8), %ymm1     /* A[i   .. i+3] */
        vaddpd   %ymm1, %ymm0, %ymm0
        vmovupd  8(%r12,%rax,8), %ymm1    /* A[i+1 .. i+4] */
        vaddpd   %ymm1, %ymm0, %ymm0
        vdivpd   %ymm4, %ymm0, %ymm0
        vmovupd  %ymm0, (%r13,%rax,8)
        add      $4, %rax
        dec      %rbx
        jne      .Lv1
.Lvdone1:
        cmp   %r8, %r10
        ja    .Lrdone1
        mov   %r10, %rax
.Lr1:
        movsd -8(%r12,%rax,8), %xmm0
        addsd (%r12,%rax,8), %xmm0
        addsd 8(%r12,%rax,8), %xmm0
        divsd %xmm5, %xmm0
        movsd %xmm0, (%r13,%rax,8)
        inc   %rax
        cmp   %r8, %rax
        jbe   .Lr1
.Lrdone1:

        /* ---------- pass 2: B -> A ---------- */
        lea   8(%rcx), %r12           /* r12 = B + 1  (source)  */
        lea   8(%rdx), %r13           /* r13 = A + 1  (destination) */
        xor   %eax, %eax
        mov   %r9, %rbx
        test  %rbx, %rbx
        je    .Lvdone2
.Lv2:
        vmovupd -8(%r12,%rax,8), %ymm0
        vmovupd  (%r12,%rax,8), %ymm1
        vaddpd   %ymm1, %ymm0, %ymm0
        vmovupd  8(%r12,%rax,8), %ymm1
        vaddpd   %ymm1, %ymm0, %ymm0
        vdivpd   %ymm4, %ymm0, %ymm0
        vmovupd  %ymm0, (%r13,%rax,8)
        add      $4, %rax
        dec      %rbx
        jne      .Lv2
.Lvdone2:
        cmp   %r8, %r10
        ja    .Lrdone2
        mov   %r10, %rax
.Lr2:
        movsd -8(%r12,%rax,8), %xmm0
        addsd (%r12,%rax,8), %xmm0
        addsd 8(%r12,%rax,8), %xmm0
        divsd %xmm5, %xmm0
        movsd %xmm0, (%r13,%rax,8)
        inc   %rax
        cmp   %r8, %rax
        jbe   .Lr2
.Lrdone2:

        dec   %rdi
        jne   .Ltstep

        add   $8, %rsp
        pop   %r15
        pop   %r14
        pop   %r13
        pop   %r12
        pop   %rbx
        pop   %rbp
        ret
        .size jacobi1d, .-jacobi1d
