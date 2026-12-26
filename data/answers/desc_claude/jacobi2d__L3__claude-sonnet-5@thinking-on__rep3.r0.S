/* x86-64 AT&T assembly implementation of jacobi2d
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64 calling convention:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

.section .rodata
.align 32
.Lpoint2:
    .double 0.2

.section .text

/* Macro performing one stencil pass: DSTP[i][j] = 0.2*(SRCP[i][j] +
 * SRCP[i][j-1] + SRCP[i][j+1] + SRCP[i-1][j] + SRCP[i+1][j])
 * for all interior (i,j), using registers:
 *   r8  = n
 *   r14 = n-2  (interior count, rows and columns)
 *   rbp = n*8  (row stride in bytes)
 *   ymm15 = broadcast(0.2)
 * Scratch used: rax, rcx, rsi, rdi, r9, r11, r15, ymm0-ymm4/xmm0-xmm4
 */
.macro STENCIL SRCP, DSTP
    movq $1, %rsi                       /* i = 1 */
.Lrowloop\@:
    cmpq %r14, %rsi
    jg   .Lrowdone\@

    movq %rsi, %rax
    imulq %r8, %rax
    incq %rax                           /* rax = i*n + 1 (index of [i][1]) */

    leaq (\SRCP,%rax,8), %r9            /* cur_ptr  = &SRCP[i][1]   */
    movq %r9, %r11
    subq %rbp, %r11                     /* up_ptr   = &SRCP[i-1][1] */
    movq %r9, %r15
    addq %rbp, %r15                     /* down_ptr = &SRCP[i+1][1] */
    leaq (\DSTP,%rax,8), %rdi           /* dst_ptr  = &DSTP[i][1]   */

    movq %r14, %rcx                     /* column counter = n-2 */

.Lcolvec\@:
    cmpq $4, %rcx
    jl   .Lcoltail\@

    vmovupd    (%r9), %ymm0             /* cur   */
    vmovupd  -8(%r9), %ymm1             /* left  */
    vmovupd   8(%r9), %ymm2             /* right */
    vmovupd    (%r11), %ymm3            /* up    */
    vmovupd    (%r15), %ymm4            /* down  */

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%rdi)

    addq $32, %r9
    addq $32, %r11
    addq $32, %r15
    addq $32, %rdi
    subq $4, %rcx
    jmp  .Lcolvec\@

.Lcoltail\@:
    testq %rcx, %rcx
    jz   .Lcoldone\@

.Lcolscalar\@:
    movsd   (%r9), %xmm0
    movsd -8(%r9), %xmm1
    addsd %xmm1, %xmm0
    movsd  8(%r9), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r11), %xmm1
    addsd %xmm1, %xmm0
    movsd (%r15), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%rdi)

    addq $8, %r9
    addq $8, %r11
    addq $8, %r15
    addq $8, %rdi
    decq %rcx
    jnz  .Lcolscalar\@

.Lcoldone\@:
    incq %rsi
    jmp  .Lrowloop\@

.Lrowdone\@:
.endm

.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rsi, %r8            /* n */
    movq %rdx, %rbx            /* A */
    movq %rcx, %r12            /* B */
    movq %rdi, %r13            /* tsteps */

    leaq -2(%r8), %r14         /* interior count = n-2 */
    testq %r14, %r14
    jle .Ldone

    movq %r8, %rbp
    shlq $3, %rbp               /* rbp = n*8 (row stride in bytes) */

    vbroadcastsd .Lpoint2(%rip), %ymm15

.Ltstep_loop:
    testq %r13, %r13
    jle .Ldone

    STENCIL %rbx, %r12          /* A -> B */
    STENCIL %r12, %rbx          /* B -> A */

    decq %r13
    jmp .Ltstep_loop

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size jacobi2d, .-jacobi2d
