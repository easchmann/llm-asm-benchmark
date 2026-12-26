/* jacobi2d: 5-point Jacobi stencil, AVX2
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Register plan (after prologue):
 *   r13 = A base            r14 = B base
 *   r15 = remaining tsteps
 *   r10 = n*8 (row byte stride)
 *   r11 = n-2 (interior count per dimension)
 *   ymm15 = 0.2 broadcast
 *
 * Kernel (inlined via macro, so no register aliasing hazards):
 *   r8 = src base, r9 = dst base
 *   scratch: rax, rbx, rcx, rdx, rsi, rdi, r12
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

/* SWEEP src -> dst ; src in r8, dst in r9 ; unique label suffix \id */
.macro  SWEEP id
        lea     (%r8,%r10,1), %rax      /* rax = &src[1][0] */
        lea     (%r9,%r10,1), %rbx      /* rbx = &dst[1][0] */
        mov     %r11, %r12              /* r12 = row counter = n-2 */

.Lrow\id:
        lea     8(%rax), %rcx           /* rcx = &src[i][1] */
        lea     8(%rbx), %rdi           /* rdi = &dst[i][1] */
        mov     %r11, %rdx              /* rdx = columns remaining */
        mov     %rcx, %rsi
        sub     %r10, %rsi              /* rsi = &src[i-1][1] (up) */

        cmp     $4, %rdx
        jb      .Lsc\id

.Lvec\id:
        vmovupd (%rcx), %ymm0           /* center */
        vmovupd -8(%rcx), %ymm1         /* left   */
        vmovupd 8(%rcx), %ymm2          /* right  */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rsi), %ymm3           /* up     */
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd (%rsi,%r10,2), %ymm4    /* down = up + 2 rows */
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)

        add     $32, %rcx
        add     $32, %rsi
        add     $32, %rdi
        sub     $4, %rdx
        cmp     $4, %rdx
        jae     .Lvec\id

.Lsc\id:
        test    %rdx, %rdx
        jz      .Lrowend\id
.Lsloop\id:
        vmovsd  (%rcx), %xmm0
        vaddsd  -8(%rcx), %xmm0, %xmm0
        vaddsd  8(%rcx), %xmm0, %xmm0
        vaddsd  (%rsi), %xmm0, %xmm0
        vaddsd  (%rsi,%r10,2), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        add     $8, %rcx
        add     $8, %rsi
        add     $8, %rdi
        dec     %rdx
        jnz     .Lsloop\id

.Lrowend\id:
        add     %r10, %rax
        add     %r10, %rbx
        dec     %r12
        jnz     .Lrow\id
.endm

jacobi2d:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi
        jle     .Ldone                  /* tsteps <= 0 */

        mov     %rsi, %r11
        sub     $2, %r11
        jle     .Ldone                  /* n <= 2: no interior points */

        mov     %rsi, %r10
        shl     $3, %r10                /* row stride in bytes */

        vbroadcastsd .LC02(%rip), %ymm15

        mov     %rdx, %r13              /* A */
        mov     %rcx, %r14              /* B */
        mov     %rdi, %r15              /* tsteps */

.Ltloop:
        /* B = f(A) */
        mov     %r13, %r8
        mov     %r14, %r9
        SWEEP   0

        /* A = f(B) */
        mov     %r14, %r8
        mov     %r13, %r9
        SWEEP   1

        dec     %r15
        jnz     .Ltloop

        vzeroupper
.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.LC02:
        .long   0x9999999a              /* 0.2 (double, low word)  */
        .long   0x3fc99999              /* 0.2 (double, high word) */

        .section .note.GNU-stack,"",@progbits
