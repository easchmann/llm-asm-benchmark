        .section .rodata
        .p2align 3
.LC0:
        .double 0.2

        .text
        .globl jacobi2d
        .type jacobi2d, @function
jacobi2d:
        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r13          /* tsteps */
        movq    %rsi, %r14          /* n */
        movq    %rdx, %r15          /* A */
        movq    %rcx, %r12          /* B */

        testq   %r13, %r13
        jle     .Ldone
        cmpq    $3, %r14
        jl      .Ldone

        vbroadcastsd .LC0(%rip), %ymm15

        leaq    0(,%r14,8), %rbx    /* rbx = row stride bytes */

.Ltloop:
        /* ===== pass 1: B = f(A) ===== */
        leaq    (%r15,%rbx), %r10   /* r10 = &A[1][0]  (src row base) */
        leaq    (%r12,%rbx), %r11   /* r11 = &B[1][0]  (dst row base) */
        movq    %r14, %r8
        subq    $2, %r8             /* r8 = n-2 rows */

.Lrow1:
        leaq    8(%r10), %rsi       /* rsi = &A[i][1]    center */
        movq    %rsi, %rdx
        subq    %rbx, %rdx          /* rdx = &A[i-1][1]  up */
        leaq    (%rsi,%rbx), %rax   /* rax = &A[i+1][1]  down */
        leaq    8(%r11), %rdi       /* rdi = &B[i][1]    dst */

        movq    %r14, %r9
        subq    $2, %r9             /* r9 = n-2 = T */
        movq    %r9, %rcx
        shrq    $2, %rcx            /* rcx = T/4 = nvec */
        andq    $3, %r9             /* r9  = T mod 4 = nscal */

        testq   %rcx, %rcx
        jz      .Lscal1

.Lvec1:
        vmovupd -8(%rsi), %ymm0     /* left   */
        vmovupd  (%rsi),  %ymm1     /* center */
        vmovupd  8(%rsi), %ymm2     /* right  */
        vmovupd  (%rdx),  %ymm3     /* up     */
        vmovupd  (%rax),  %ymm4     /* down   */
        vaddpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi)

        addq    $32, %rsi
        addq    $32, %rdx
        addq    $32, %rax
        addq    $32, %rdi
        decq    %rcx
        jnz     .Lvec1

.Lscal1:
        testq   %r9, %r9
        jz      .Lrowend1

.Lsc1:
        movsd   -8(%rsi), %xmm0
        addsd     (%rsi), %xmm0
        addsd    8(%rsi), %xmm0
        addsd     (%rdx), %xmm0
        addsd     (%rax), %xmm0
        mulsd     %xmm15, %xmm0
        movsd     %xmm0, (%rdi)

        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %rax
        addq    $8, %rdi
        decq    %r9
        jnz     .Lsc1

.Lrowend1:
        addq    %rbx, %r10
        addq    %rbx, %r11
        decq    %r8
        jnz     .Lrow1

        /* ===== pass 2: A = f(B) (using the just-updated B) ===== */
        leaq    (%r12,%rbx), %r10   /* r10 = &B[1][0]  (src row base) */
        leaq    (%r15,%rbx), %r11   /* r11 = &A[1][0]  (dst row base) */
        movq    %r14, %r8
        subq    $2, %r8

.Lrow2:
        leaq    8(%r10), %rsi
        movq    %rsi, %rdx
        subq    %rbx, %rdx
        leaq    (%rsi,%rbx), %rax
        leaq    8(%r11), %rdi

        movq    %r14, %r9
        subq    $2, %r9
        movq    %r9, %rcx
        shrq    $2, %rcx
        andq    $3, %r9

        testq   %rcx, %rcx
        jz      .Lscal2

.Lvec2:
        vmovupd -8(%rsi), %ymm0
        vmovupd  (%rsi),  %ymm1
        vmovupd  8(%rsi), %ymm2
        vmovupd  (%rdx),  %ymm3
        vmovupd  (%rax),  %ymm4
        vaddpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi)

        addq    $32, %rsi
        addq    $32, %rdx
        addq    $32, %rax
        addq    $32, %rdi
        decq    %rcx
        jnz     .Lvec2

.Lscal2:
        testq   %r9, %r9
        jz      .Lrowend2

.Lsc2:
        movsd   -8(%rsi), %xmm0
        addsd     (%rsi), %xmm0
        addsd    8(%rsi), %xmm0
        addsd     (%rdx), %xmm0
        addsd     (%rax), %xmm0
        mulsd     %xmm15, %xmm0
        movsd     %xmm0, (%rdi)

        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %rax
        addq    $8, %rdi
        decq    %r9
        jnz     .Lsc2

.Lrowend2:
        addq    %rbx, %r10
        addq    %rbx, %r11
        decq    %r8
        jnz     .Lrow2

        decq    %r13
        jnz     .Ltloop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size jacobi2d, .-jacobi2d
