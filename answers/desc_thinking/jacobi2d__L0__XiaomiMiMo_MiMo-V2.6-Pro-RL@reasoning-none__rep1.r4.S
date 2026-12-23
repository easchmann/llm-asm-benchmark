    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    /* rdi=tsteps, rsi=n, rdx=A, rcx=B */
    pushq   %rbp
    movq    %rsp, %rbp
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

    movabsq $0x3FC999999999999A, %rax
    movq    %rax, %xmm15        /* xmm15 = 0.2 */
    leaq    0(,%r14,8), %rbx    /* rbx = 8*n  (row stride bytes) */

    movq    %r15, %r8           /* curA = A */
    movq    %r12, %r9           /* curB = B */

.Ltloop:
    /* ================= pass 1: curB = f(curA) ================= */
    movq    %r8, %r10           /* src base = curA */
    movq    %r9, %r11           /* dst base = curB */

    leaq    (%r10,%rbx), %rsi   /* rsi = &curA[1][0] */
    leaq    (%r11,%rbx), %r11
    addq    $8, %r11            /* r11 = &curB[1][1]  (dest for current row) */

    movq    %r14, %rdx
    subq    $2, %rdx            /* rdx = n-2 rows */

.Lrow1:
    /* rcx = j, start at 0 for vector body. Vector width 4 doubles. */
    xorl    %ecx, %ecx
    jmp     .Lchk1

.Lvec1:
    /* current row: curA[i][j .. j+3] */
    vmovupd     (%rsi,%rcx,8), %ymm0
    vmovupd     -8(%rsi,%rcx,8), %ymm1
    vmovupd     8(%rsi,%rcx,8), %ymm2
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm2, %ymm0, %ymm0

    /* down row: curA[i+1][j .. j+3] = curA[i][j]+stride */
    leaq    (%rsi,%rcx,8), %rax
    addq    %rbx, %rax          /* rax -> curA[i+1][j] */
    vmovupd     (%rax), %ymm3
    vaddpd      %ymm3, %ymm0, %ymm0

    /* up row: curA[i-1][j .. j+3] = curA[i][j]-stride */
    subq    %rbx, %rax          /* rax -> curA[i-1][j] */
    vmovupd     (%rax), %ymm1
    vaddpd      %ymm1, %ymm0, %ymm0

    vmulpd      %ymm15, %ymm0, %ymm0
    vmovupd     %ymm0, (%r11,%rcx,8)

    addq    $4, %rcx

.Lchk1:
    leaq    4(%rcx), %rax
    cmpq    %r14, %rax
    jle     .Lvec1

.Lscal1:
    cmpq    %r14, %rcx
    jge     .Lrowend1

    /* scalar loop: j from rcx .. n-1 (inclusive of n-1 since we write to dst[j]) */
    movsd   (%rsi,%rcx,8), %xmm0
    addsd   -8(%rsi,%rcx,8), %xmm0
    addsd   8(%rsi,%rcx,8), %xmm0

    leaq    (%rsi,%rcx,8), %rax
    addq    %rbx, %rax          /* rax -> curA[i+1][j] */
    addsd   (%rax), %xmm0
    subq    %rbx, %rax          /* rax -> curA[i-1][j] */
    addsd   (%rax), %xmm0

    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r11,%rcx,8)

    incq    %rcx
    jmp     .Lscal1

.Lrowend1:
    addq    %rbx, %rsi
    addq    %rbx, %r11
    decq    %rdx
    jnz     .Lrow1

    /* ================= pass 2: curA = f(curB) ================= */
    movq    %r9, %rsi
    movq    %r8, %r11
    addq    %rbx, %rsi
    addq    $8, %rsi            /* src = &curB[1][1]  (not needed, we index from 0) */
    /* simpler: keep src as &curB[1][0] */
    subq    $8, %rsi
    addq    %rbx, %r11
    addq    $8, %r11            /* dst = &curA[1][1] */

    movq    %r14, %rdx
    subq    $2, %rdx

.Lrow2:
    xorl    %ecx, %ecx
    jmp     .Lchk2

.Lvec2:
    vmovupd     (%rsi,%rcx,8), %ymm0
    vmovupd     -8(%rsi,%rcx,8), %ymm1
    vmovupd     8(%rsi,%rcx,8), %ymm2
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm2, %ymm0, %ymm0

    leaq    (%rsi,%rcx,8), %rax
    addq    %rbx, %rax
    vmovupd     (%rax), %ymm3
    vaddpd      %ymm3, %ymm0, %ymm0

    subq    %rbx, %rax
    vmovupd     (%rax), %ymm1
    vaddpd      %ymm1, %ymm0, %ymm0

    vmulpd      %ymm15, %ymm0, %ymm0
    vmovupd     %ymm0, (%r11,%rcx,8)

    addq    $4, %rcx

.Lchk2:
    leaq    4(%rcx), %rax
    cmpq    %r14, %rax
    jle     .Lvec2

.Lscal2:
    cmpq    %r14, %rcx
    jge     .Lrowend2

    movsd   (%rsi,%rcx,8), %xmm0
    addsd   -8(%rsi,%rcx,8), %xmm0
    addsd   8(%rsi,%rcx,8), %xmm0

    leaq    (%rsi,%rcx,8), %rax
    addq    %rbx, %rax
    addsd   (%rax), %xmm0
    subq    %rbx, %rax
    addsd   (%rax), %xmm0

    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r11,%rcx,8)

    incq    %rcx
    jmp     .Lscal2

.Lrowend2:
    addq    %rbx, %rsi
    addq    %rbx, %r11
    decq    %rdx
    jnz     .Lrow2

    /* swap roles of A and B for the next time step */
    movq    %r8, %rax
    movq    %r9, %r8
    movq    %rax, %r9

    decq    %r13
    jnz     .Ltloop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi2d, .-jacobi2d
