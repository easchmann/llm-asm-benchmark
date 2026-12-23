/* call-id: 923108 */
/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * repeat tsteps times:
 *     for i in 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *     for i in 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

jacobi1d:
        .cfi_startproc
        /* Nothing to do if there are no interior points (n < 3 excluded by
           contract, but stay safe). count = n - 2 */
        mov     %rsi, %r8
        sub     $2, %r8                 /* r8 = number of interior points */
        jle     .Ldone

        push    %rbx
        .cfi_def_cfa_offset 16
        .cfi_offset 3, -16
        push    %rbp
        .cfi_def_cfa_offset 24
        .cfi_offset 6, -24
        push    %r12
        .cfi_def_cfa_offset 32
        .cfi_offset 12, -32
        push    %r13
        .cfi_def_cfa_offset 40
        .cfi_offset 13, -40

        mov     %rdi, %r12              /* r12 = tsteps */
        mov     %rdx, %rbp              /* rbp = A */
        mov     %rcx, %rbx              /* rbx = B */
        mov     %r8,  %r13              /* r13 = count = n-2 */

        /* broadcast 3.0 into ymm15 */
        vbroadcastsd .LC3(%rip), %ymm15

.Ltstep_loop:
        /* ---- sweep 1: B[1..n-2] from A ---- */
        mov     %rbp, %rsi              /* src = A */
        mov     %rbx, %rdi              /* dst = B */
        call    .Lstencil

        /* ---- sweep 2: A[1..n-2] from B ---- */
        mov     %rbx, %rsi              /* src = B */
        mov     %rbp, %rdi              /* dst = A */
        call    .Lstencil

        dec     %r12
        jnz     .Ltstep_loop

        vzeroupper
        pop     %r13
        .cfi_def_cfa_offset 32
        pop     %r12
        .cfi_def_cfa_offset 24
        pop     %rbp
        .cfi_def_cfa_offset 16
        pop     %rbx
        .cfi_def_cfa_offset 8
.Ldone:
        ret

/* ------------------------------------------------------------------
 * Local helper (reached only via the `call` above, so it is not an
 * external function call; it never leaves this symbol).
 *
 *   rsi = src base, rdi = dst base, r13 = count (>0), ymm15 = {3.0 x4}
 *   writes dst[1 .. count], reads src[0 .. count+1]
 *   clobbers: rax, rcx, rdx, r8, r9, r10, ymm0-ymm3, xmm0-xmm3
 * ------------------------------------------------------------------ */
.Lstencil:
        mov     %r13, %rcx              /* remaining elements */
        xor     %rax, %rax              /* index j: element i = j+1 */

        cmp     $4, %rcx
        jb      .Lstail

        mov     %rcx, %r9
        and     $-4, %r9                /* r9 = vector element count */

        .p2align 4
.Lsvec:
        /* i = j+1 : load src[i-1], src[i], src[i+1] = src[j], src[j+1], src[j+2] */
        vmovupd (%rsi,%rax,8), %ymm0            /* src[j+0 .. j+3]  (left)   */
        vmovupd 8(%rsi,%rax,8), %ymm1           /* src[j+1 .. j+4]  (center) */
        vmovupd 16(%rsi,%rax,8), %ymm2          /* src[j+2 .. j+5]  (right)  */
        vaddpd  %ymm1, %ymm0, %ymm0             /* left + center */
        vaddpd  %ymm2, %ymm0, %ymm0             /* + right */
        vdivpd  %ymm15, %ymm0, %ymm0            /* / 3.0 */
        vmovupd %ymm0, 8(%rdi,%rax,8)           /* dst[j+1 .. j+4] */

        add     $4, %rax
        cmp     %r9, %rax
        jb      .Lsvec

        sub     %r9, %rcx                       /* leftover count */
        jz      .Lsret

.Lstail:
        /* scalar remainder: rax = current j, rcx = how many left */
        .p2align 4
.Lsscal:
        vmovsd  (%rsi,%rax,8), %xmm0            /* src[i-1] */
        vaddsd  8(%rsi,%rax,8), %xmm0, %xmm0    /* + src[i]   */
        vaddsd  16(%rsi,%rax,8), %xmm0, %xmm0   /* + src[i+1] */
        vdivsd  %xmm15, %xmm0, %xmm0            /* / 3.0 */
        vmovsd  %xmm0, 8(%rdi,%rax,8)           /* dst[i] */

        inc     %rax
        dec     %rcx
        jnz     .Lsscal

.Lsret:
        ret
        .cfi_endproc
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align 8
.LC3:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
