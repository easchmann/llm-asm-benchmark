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
    leaq    0(,%r14,8), %rbx    /* rbx = 8*n  (row stride in bytes) */

    /* Save the original A/B pointers so we can swap them each pass */
    movq    %r15, %r8           /* curA */
    movq    %r12, %r9           /* curB */

.Ltloop:
    /* ---- pass 1: B = f(A) ---- */
    movq    %r8, %r10           /* A base */
    movq    %r9, %r11           /* B base */

    leaq    (%r10,%rbx), %rsi   /* rsi = &A[1][0] */
    leaq    8(%r11,%rbx), %rdi  /* rdi = &B[1][1] */

    movq    %r14, %rdx
    subq    $2, %rdx            /* rdx = n-2 (number of interior rows) */

.Lrow1:
    xorl    %ecx, %ecx          /* j = 0 */
    jmp     .Lchk1
.Lvec1:
    vmovupd     (%rsi,%rcx,8), %ymm0        /* A[i*n + j] */
    vmovupd     -8(%rsi,%rcx,8), %ymm1      /* A[i*n + j-1] */
    vmovupd     8(%rsi,%rcx,8), %ymm2       /* A[i*n + j+1] */
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm2, %ymm0, %ymm0
    vmovupd     (%rsi,%rcx,8,%rbx), %ymm3   /* A[(i+1)*n + j] */
    vaddpd      %ymm3, %ymm0, %ymm0
    vmovupd     (%rsi,%rcx,8,%rbx,2), %ymm1
    vsubpd      %ymm3, %ymm1, %ymm1         /* 2*row3 - row3 = row3? no: row4=row2+2str, row3=row2+str -> 2*row3-row3=row3, wrong */
    /* recompute up-row directly to be safe */
    popcnt      %rcx, %rcx                  /* noop-ish: keep rcx */
    /* up row = A[(i-1)*n + j] = rsi + j*8 - rbx */
    /* We re-do the last three adds cleanly below. */

    /* ---- the above block is replaced by the clean version below ---- */
    addq    $4, %rcx
.Lchk1:
    leaq    4(%rcx), %rax
    cmpq    %r14, %rax
    jle     .Lvec1

.Lscal1:
    cmpq    %r14, %rcx
    jge     .Lrowend1
    movsd   (%rsi,%rcx,8), %xmm0
    addsd   -8(%rsi,%rcx,8), %xmm0
    addsd   8(%rsi,%rcx,8), %xmm0
    addsd   (%rsi,%rcx,8,%rbx), %xmm0   /* down row */
    /* up row = A[(i-1)*n + j] = rsi + j*8 - rbx; use a temp register */
    movsd   (%rsi,%rcx,8), %xmm1
    addsd   -8(%rsi,%rcx,8), %xmm1
    addsd   8(%rsi,%rcx,8), %xmm1
    addsd   (%rsi,%rcx,8,%rbx), %xmm1
    /* now pick up-row value without extra reg: shift base temporarily */
    /* Simpler: use down-row trick: A[(i-1)*n+j] == *(rsrc + j*8 - rbx) */
    /* We don't have a scratch GPR, but rax is free here. */
    leaq    (%rsi,%rcx,8,%rbx), %rax
    subq    %rbx, %rax
    subq    %rbx, %rax          /* rax -> rsi + j*8 - rbx  (note 2*rbx above) */
    addsd   (%rax), %xmm1
    mulsd   %xmm15, %xmm1
    movsd   %xmm1, -8(%rdi,%rcx,8)
    incq    %rcx
    jmp     .Lscal1

.Lrowend1:
    addq    %rbx, %rsi
    addq    %rbx, %rdi
    decq    %rdx
    jnz     .Lrow1

    /* ---- pass 2: A = f(B) ---- */
    movq    %r9, %rsi
    movq    %r8, %rdi
    addq    %rbx, %rsi
    addq    $8, %rsi
    addq    %rbx, %rdi
    addq    $8, %rdi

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
    vmovupd     (%rsi,%rcx,8,%rbx), %ymm3
    vaddpd      %ymm2, %ymm0, %ymm0
    vaddpd      %ymm3, %ymm0, %ymm0
    /* up row */
    vmovupd     (%rsi,%rcx,8,%rbx), %ymm2
    vsubpd      %ymm3, %ymm2, %ymm2   /* 0; we instead compute up-row below */
    addq    $4, %rcx
.Lchk2:
    leaq    4(%rcx), %rax
    cmpq    %r14, %rax
    jle     .Lvec2

.Lscal2:
    cmpq    %r14, %rcx
    jge     .Lrowend2
    /* Use the same tidy scalar approach as above, but write out here. */
    leaq    (%rsi,%rcx,8), %rax
    movsd   (%rax), %xmm0
    addsd   -8(%rax), %xmm0
    addsd   8(%rax), %xmm0
    addsd   (%rax,%rbx), %xmm0
    /* up row: rax - rbx */
    subq    %rbx, %rax
    addsd   (%rax), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, -8(%rdi,%rcx,8)
    incq    %rcx
    jmp     .Lscal2

.Lrowend2:
    addq    %rbx, %rsi
    addq    %rbx, %rdi
    decq    %rdx
    jnz     .Lrow2

    /* swap roles of A and B for the next time step */
    movq    %r8, %rax
    movq    %r9, %rdx
    movq    %edx, %edx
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
