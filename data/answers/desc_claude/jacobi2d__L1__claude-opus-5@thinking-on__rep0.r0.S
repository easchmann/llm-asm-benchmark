/* jacobi2d: void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *   repeat tsteps times:
 *     B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
 *     A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
 *   for 1 <= i,j <= n-2
 *
 * x86-64 System V, AT&T syntax, AVX (no AVX-512).
 */

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function

/* ---------------------------------------------------------------------------
 * Macro: one full sweep  dst[interior] = 0.2 * stencil(src)
 *
 * Inputs (set up by caller of the macro):
 *   %r14 = src base pointer
 *   %r15 = dst base pointer
 *   %rsi = n
 *   %r8  = row stride in bytes (n*8)
 *   %r12 = byte length of the vectorizable part of a row ((n-2) & ~3)*8
 *   %r13 = byte length of the whole interior of a row      (n-2)*8
 *   %ymm15 = broadcast 0.2
 *
 * Clobbers: rax, r9, r10, r11, rbx, rbp, ymm0
 * ------------------------------------------------------------------------- */
.macro  STENCIL suf
        lea     (%r14,%r8), %r10        /* p_cur = &src[1][0]            */
        lea     (%r15,%r8), %rbx        /* p_dst = &dst[1][0]            */
        mov     %rsi, %r9
        sub     $2, %r9                 /* number of interior rows (>=1) */

.Lrow\suf:
        mov     %r10, %r11
        sub     %r8, %r11               /* p_up   = p_cur - stride       */
        lea     (%r10,%r8), %rbp        /* p_down = p_cur + stride       */

        xor     %eax, %eax              /* byte offset k*8, k = j-1      */

        /* ---- 4-wide AVX part ---- */
.Lvec\suf:
        cmp     %r12, %rax
        jae     .Ltail\suf
        vmovupd 8(%r10,%rax), %ymm0             /* A[i][j]      */
        vaddpd  (%r10,%rax), %ymm0, %ymm0       /* A[i][j-1]    */
        vaddpd  16(%r10,%rax), %ymm0, %ymm0     /* A[i][j+1]    */
        vaddpd  8(%rbp,%rax), %ymm0, %ymm0      /* A[i+1][j]    */
        vaddpd  8(%r11,%rax), %ymm0, %ymm0      /* A[i-1][j]    */
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 8(%rbx,%rax)
        add     $32, %rax
        jmp     .Lvec\suf

        /* ---- scalar remainder ---- */
.Ltail\suf:
        cmp     %r13, %rax
        jae     .Lrowend\suf
        vmovsd  8(%r10,%rax), %xmm0
        vaddsd  (%r10,%rax), %xmm0, %xmm0
        vaddsd  16(%r10,%rax), %xmm0, %xmm0
        vaddsd  8(%rbp,%rax), %xmm0, %xmm0
        vaddsd  8(%r11,%rax), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 8(%rbx,%rax)
        add     $8, %rax
        jmp     .Ltail\suf

.Lrowend\suf:
        add     %r8, %r10
        add     %r8, %rbx
        dec     %r9
        jnz     .Lrow\suf
.endm

/* ------------------------------------------------------------------------- */

jacobi2d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi
        jle     .Lout

        cmp     $3, %rsi
        jl      .Lout

        mov     %rsi, %r8
        shl     $3, %r8                 /* stride = n*8 bytes            */

        mov     %rsi, %r13
        sub     $2, %r13                /* m = n-2                       */
        mov     %r13, %r12
        and     $-4, %r12               /* m & ~3                        */
        shl     $3, %r12                /* vector byte length            */
        shl     $3, %r13                /* total interior byte length    */

        vbroadcastsd .LC02(%rip), %ymm15

.Ltstep:
        /* ---- B <- stencil(A) ---- */
        mov     %rdx, %r14
        mov     %rcx, %r15
        STENCIL a

        /* ---- A <- stencil(B) ---- */
        mov     %rcx, %r14
        mov     %rdx, %r15
        STENCIL b

        dec     %rdi
        jnz     .Ltstep

        vzeroupper
.Lout:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .p2align 3
.LC02:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
