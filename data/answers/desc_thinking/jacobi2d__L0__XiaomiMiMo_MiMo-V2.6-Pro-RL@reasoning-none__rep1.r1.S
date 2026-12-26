    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp

    testq   %rdi, %rdi
    jle     .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    vmovsd  .LCfive(%rip), %xmm10
    leaq    -1(%rsi), %rax
.Ltloop:
    /* B -> A */
    movq    %rdx, %r8
    movq    %rcx, %r9
    call    .Lpass
    /* A -> B */
    movq    %rcx, %r8
    movq    %rdx, %r9
    call    .Lpass
    decq    %rdi
    jg      .Ltloop

.Ldone:
    addq    $16, %rsp
    popq    %rbp
    ret

/* r8 = src, r9 = dst, xmm10 = 5.0 constant */
.Lpass:
    leaq    (%rax,%rsi,8), %r11
    leaq    8(,%rsi,8), %r10
    movq    %rsi, -8(%rbp)
    salq    $3, %r10
    vpcmpeqd %ymm0, %ymm0, %ymm0
    vpsllq  $53, %ymm0, %ymm0
    vpsrlq  $2, %ymm0, %ymm0
    leaq    -2(%rsi), %rcx
    movq    %rsi, -16(%rbp)
    leaq    8(%r8), %rsi
.Lrow:
    xorl    %r8d, %r8d
    cmpq    $32, %rcx
    jl      .Ltail
.Lvec:
    vmovupd (%rsi), %ymm1
    vaddpd  8(%rsi), %ymm1, %ymm1
    vaddpd  -8(%rsi), %ymm1, %ymm1
    vaddpd  (%rsi,%r11), %ymm1, %ymm1
    vaddpd  (%rsi,%r10), %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%r11)
    addq    $32, %rsi
    addq    $32, %r8
    cmpq    %rcx, %r8
    leaq    32(%r8), %rdx
    cmovle  %rdx, %r8
    jle     .Lvec
.Ltail:
    movq    -8(%rbp), %r9
    subq    $2, %r9
    movq    -16(%rbp), %r8
    /* continue with scalar remainder */
    jmp     .Lscalar

.Lscalar:
    movq    %rsi, %r8
    /* compute remaining j offsets from the original row start */
    movq    -8(%rbp), %rcx
    movq    %rcx, %r9
    /* r11 = (n-1)*8, r10 = (n+1)*8 ... recomputed below */
    leaq    (%r9,%rsi,8), %r8
    /* reset index registers for the scalar loop */
    movq    -8(%rbp), %r9
    subq    $2, %r9
    movq    %r9, %rcx
    /* Use the already-computed vector count in r8 for the j start offset */
    leaq    (%rsi,%r8), %r8
    movq    -8(%rbp), %rdx
    /* r11 and r10 already hold (n-1)*8 and (n+1)*8 */
    movl    $1, %r12d
    leaq    8(%r8), %r12
    cmpq    %rcx, %r8
    jge     .Lrowdone
    /* r12 = &row[1] + j*8, r13 = j counter */
    movq    %r8, %r13
    /* base pointers for the four neighbours of A[i][j] */
    /* Use rsi as the pointer into row i; offsets r11, r10 for rows i-1, i+1 */
.Lsloop:
    movsd   (%rsi), %xmm1
    addsd   8(%rsi), %xmm1
    addsd   -8(%rsi), %xmm1
    addsd   (%rsi,%r11), %xmm1
    addsd   (%rsi,%r10), %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, (%rsi,%r11)
    addq    $8, %rsi
    addq    $8, %r8
    cmpq    %rcx, %r8
    jl      .Lsloop
.Lrowdone:
    movq    -16(%rbp), %rsi
    /* advance to next row: rsi += 8 (start of row at col 1) */
    subq    %rsi, %rsi
    movq    -8(%rbp), %r9
    /* restore the row start pointer */
    addq    $8, %rsi
    /* add one row's worth of bytes to the destination cursor */
    /* we need to move to the next row: continue looping while i < n-1 */
    /* recompute row boundaries each iteration using rax = n-1, and i */
    /* Use r13 as the row index counter; we started at row 1 */
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LCfive:
    .double 5.0
    .section .note.GNU-stack, "", @progbits
