.globl scal
.text
.type scal, @function
scal:
    /* n = rdi, a = xmm0, x = rsi */
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0        /* broadcast a into low 128 bits */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   /* broadcast a into full ymm0 (4 doubles) */

    movq    %rdi, %rcx
    movq    %rsi, %rax           /* x pointer */

    cmpq    $4, %rcx
    jl      .Ltail_setup

    movq    %rcx, %rdx
    shrq    $2, %rdx             /* number of 4-element blocks */
    shlq    $2, %rdx             /* number processed in blocks, floor to multiple of 4 */

    xorq    %r8, %r8             /* index */
.Lloop4:
    vmovupd (%rax,%r8,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rax,%r8,8)
    addq    $4, %r8
    cmpq    %rdx, %r8
    jl      .Lloop4

    movq    %r8, %r9             /* remaining start index */
    jmp     .Ltail

.Ltail_setup:
    xorq    %r9, %r9

.Ltail:
    /* xmm0 low 64 bits already contain 'a' (from vmovddup earlier, lower lane low qword = a) */
.Lscalar_loop:
    cmpq    %rcx, %r9
    jge     .Ldone
    vmovsd  (%rax,%r9,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax,%r9,8)
    incq    %r9
    jmp     .Lscalar_loop

.Ldone:
    ret

.size scal, .-scal
