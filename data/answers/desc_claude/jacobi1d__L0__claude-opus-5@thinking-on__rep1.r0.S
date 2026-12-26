/* jacobi1d: void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1]+A[i]+A[i+1])/3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1]+B[i]+B[i+1])/3.0;
 * }
 *
 * The true divide by 3.0 is used (vdivpd/vdivsd) so results are
 * bit-identical to the C code (multiplying by 1/3 would not be).
 */

        .section .rodata
        .align 8
.LC3:   .double 3.0

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/* One stencil sweep: dst[i] = (src[i-1]+src[i]+src[i+1])/3, i = 1 .. r8
 * r8 holds the number of updated elements (n-2), uses rax, r9, ymm0/1.
 * With j = i-1 (j = 0 .. r8-1):
 *     src[i-1] -> (src + j*8)
 *     src[i]   -> 8(src + j*8)
 *     src[i+1] -> 16(src + j*8)
 *     dst[i]   -> 8(dst + j*8)
 */
        .macro  PASS src, dst
        xor     %eax, %eax
        mov     %r8, %r9
        and     $-8, %r9                 /* 8-element unrolled limit */
1:      cmp     %r9, %rax
        jge     2f
        vmovupd   (\src,%rax,8), %ymm0
        vmovupd 32(\src,%rax,8), %ymm1
        vaddpd   8(\src,%rax,8), %ymm0, %ymm0
        vaddpd  40(\src,%rax,8), %ymm1, %ymm1
        vaddpd  16(\src,%rax,8), %ymm0, %ymm0
        vaddpd  48(\src,%rax,8), %ymm1, %ymm1
        vdivpd  %ymm15, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm0,  8(\dst,%rax,8)
        vmovupd %ymm1, 40(\dst,%rax,8)
        add     $8, %rax
        jmp     1b

2:      mov     %r8, %r9
        and     $-4, %r9                 /* 4-element vector limit */
3:      cmp     %r9, %rax
        jge     4f
        vmovupd   (\src,%rax,8), %ymm0
        vaddpd   8(\src,%rax,8), %ymm0, %ymm0
        vaddpd  16(\src,%rax,8), %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 8(\dst,%rax,8)
        add     $4, %rax
        jmp     3b

4:      cmp     %r8, %rax                /* scalar tail */
        jge     5f
        vmovsd    (\src,%rax,8), %xmm0
        vaddsd   8(\src,%rax,8), %xmm0, %xmm0
        vaddsd  16(\src,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 8(\dst,%rax,8)
        inc     %rax
        jmp     4b
5:
        .endm

jacobi1d:
        .cfi_startproc
        test    %rdi, %rdi
        jle     .Ldone                   /* tsteps <= 0: nothing to do */

        mov     %rsi, %r8
        sub     $2, %r8                  /* r8 = n-2 = number of updates */
        jle     .Ldone                   /* n <= 2: nothing to do */

        vbroadcastsd .LC3(%rip), %ymm15  /* ymm15 = {3.0,3.0,3.0,3.0} */

.Ltloop:
        PASS    %rdx, %rcx               /* A -> B */
        PASS    %rcx, %rdx               /* B -> A */
        dec     %rdi
        jnz     .Ltloop

        vzeroupper
.Ldone:
        ret
        .cfi_endproc
        .size   jacobi1d, .-jacobi1d
        .section .note.GNU-stack,"",@progbits
