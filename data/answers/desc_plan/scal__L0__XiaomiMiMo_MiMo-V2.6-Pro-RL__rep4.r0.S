/*
 *  void scal(long n, double a, double *x)
 *
 *  System V AMD64 ABI:
 *      %rdi  = n   (number of doubles, n >= 1)
 *      %xmm0 = a   (scalar double)
 *      %rsi  = x   (in/out array of n doubles)
 *
 *  In-place:  for (i = 0; i < n; i++) x[i] = a * x[i];
 *
 *  Bulk is done with 256-bit AVX2 packed multiplies (4 doubles/step),
 *  then a 128-bit SSE/AVX step for a possible pair remainder, then a
 *  scalar double step for a possible last element.  Only unaligned
 *  load/store forms are used, and no access ever goes past x[n-1],
 *  so the function is safe for exactly sized allocations.
 *
 *  No calls, no stack frame, no callee-saved registers touched.
 */

        .text
        .globl  scal
        .type   scal, @function
scal:
        /* broadcast a: ymm1 = [a,a,a,a], xmm2 = [a,a]            */
        vbroadcastsd    %xmm0, %ymm1
        vmovddup        %xmm0, %xmm2

        /* L = n & ~3  (largest multiple of 4 elements <= n)     */
        movq            %rdi, %rcx
        andq            $-4, %rcx

        /* i = 0                                                 */
        xorl            %edx, %edx

        /* ---------- main loop: 4 doubles per iteration -------- */
.Lvec:
        cmpq            %rcx, %rdx
        jae             .Ltail                     /* i >= L     */
        vmulpd          (%rsi,%rdx,8), %ymm1, %ymm3
        vmovupd         %ymm3, (%rsi,%rdx,8)
        addq            $4, %rdx
        jmp             .Lvec

        /* ---------- tail ------------------------------------- */
.Ltail:
        /* r = n - L = n & 3  (remaining element count: 0..3)    */
        movq            %rdi, %rax
        andq            $3, %rax

        /* if r >= 2: one 128-bit step on x[i], x[i+1]           */
        cmpl            $2, %eax
        jb              .Lscalar
        vmulpd          (%rsi,%rdx,8), %xmm2, %xmm3
        vmovupd         %xmm3, (%rsi,%rdx,8)
        addq            $2, %rdx
        subl            $2, %eax

        /* if one element left: scalar double step on x[i]       */
.Lscalar:
        testl           %eax, %eax
        jz              .Ldone
        vmulsd          (%rsi,%rdx,8), %xmm0, %xmm3
        vmovsd          %xmm3, (%rsi,%rdx,8)

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal

        .section        .note.GNU-stack,"",@progbits
