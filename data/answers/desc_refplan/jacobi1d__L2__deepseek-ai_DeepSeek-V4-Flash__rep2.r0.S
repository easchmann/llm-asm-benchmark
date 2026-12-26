        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/* constant 3.0 broadcast */
.section .rodata
        .align 32
.LC0:
        .double 3.0, 3.0, 3.0, 3.0

.text
jacobi1d:
        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        lea     (,%rdi,2), %rdi          /* rdi = 2*tsteps (half-steps) */
        lea     -2(%rsi), %rax           /* n-2 */
        and     $-4, %rax                /* round down to multiple of 4 */
        lea     1(%rax), %r8             /* r8 = 1 + (n-2 rounded down) */
        mov     %rsi, %r9
        sub     $1, %r9                  /* r9 = n-1 */

        vbroadcastsd .LC0(%rip), %ymm2   /* ymm2 = 3.0 * 4 */
.Lhalfstep:
        test    %rdi, %rdi
        jz      .Ldone
        mov     $1, %rax                 /* i = 1 */

        /* vector part: i from 1 while i < r8 */
        cmp     %r8, %rax
        jge     .Lscalar

.Lvector:
        /* load src[i-1], src[i], src[i+1] */
        vmovupd -8(%rdx,%rax,8), %ymm0   /* A[i-1..i+2] */
        vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
        vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0      /* divide by 3.0 by multiplying by 1/3? Actually use vdivpd */
        vdivpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%rax,8)

        add     $4, %rax
        cmp     %r8, %rax
        jl      .Lvector

.Lscalar:
        cmp     %r9, %rax                /* while i < n-1 */
        jge     .Lswap

.Lscalar_loop:
        movsd   -8(%rdx,%rax,8), %xmm0
        addsd   (%rdx,%rax,8), %xmm0
        addsd   8(%rdx,%rax,8), %xmm0
        movsd   .LC0(%rip), %xmm1
        divsd   %xmm1, %xmm0
        movsd   %xmm0, (%rcx,%rax,8)
        inc     %rax
        cmp     %r9, %rax
        jl      .Lscalar_loop

.Lswap:
        xchg    %rdx, %rcx
        dec     %rdi
        jmp     .Lhalfstep

.Ldone:
        vzeroupper
        ret
        .size jacobi1d, .-jacobi1d
