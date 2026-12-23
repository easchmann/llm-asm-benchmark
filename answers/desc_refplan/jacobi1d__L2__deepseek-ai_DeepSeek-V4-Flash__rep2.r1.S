        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

.section .rodata
        .align 32
.LC0:
        .double 3.0, 3.0, 3.0, 3.0

.text
jacobi1d:
        lea     (,%rdi,2), %rdi          /* rdi = 2*tsteps */
        lea     -2(%rsi), %rax
        and     $-4, %rax
        lea     1(%rax), %r8             /* r8 = 1 + ((n-2) & ~3) */
        mov     %rsi, %r9
        sub     $1, %r9                  /* r9 = n-1 */

        vbroadcastsd .LC0(%rip), %ymm2   /* ymm2 = 3.0 (4 lanes) */

.Lhalfstep:
        test    %rdi, %rdi
        jz      .Ldone
        mov     $1, %rax

        /* vector part: i=1 while i < r8 step 4 */
        cmp     %r8, %rax
        jge     .Lscalar
.Lvector:
        vmovupd -8(%rdx,%rax,8), %ymm0   /* src[i-1..i+2] */
        vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
        vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0
        vdivpd  %ymm2, %ymm0, %ymm0      /* divide by 3.0 */
        vmovupd %ymm0, (%rcx,%rax,8)
        add     $4, %rax
        cmp     %r8, %rax
        jl      .Lvector

.Lscalar:
        cmp     %r9, %rax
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
        .size   jacobi1d, .-jacobi1d
