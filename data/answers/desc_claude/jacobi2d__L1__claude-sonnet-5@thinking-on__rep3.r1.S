/* jacobi2d: 2D Jacobi stencil computation
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64 calling convention:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

.section .rodata
.align 8
.Lconst0_2:
    .double 0.2

.text
.globl jacobi2d
.type jacobi2d,@function

/* STENCIL src, dst
 * For every interior point (i,j), 1 <= i,j <= n-2:
 *   dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
 *                      + src[i-1][j] + src[i+1][j])
 *
 * Expects:
 *   %rbx = rowbytes (n*8)
 *   %r11 = upper bound (n-1), loop runs while index < upper
 *   %xmm0 = 0.2 constant
 * Clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, xmm1, xmm2
 */
.macro STENCIL src, dst
    mov     $1, %r8                 /* i = 1 */
.Lrow_loop_\@:
    cmp     %r11, %r8
    jge     .Lrow_done_\@

    mov     %r8, %rax
    imul    %rbx, %rax              /* rax = i*rowbytes */
    lea     (\src,%rax), %r10       /* row_cur = src + i*rowbytes */
    mov     %r10, %rdi
    sub     %rbx, %rdi              /* row_up  = row_cur - rowbytes */
    lea     (%r10,%rbx), %rsi       /* row_down = row_cur + rowbytes */
    lea     (\dst,%rax), %rdx       /* dst_row */

    mov     $1, %r9                 /* j = 1 */
.Lcol_loop_\@:
    cmp     %r11, %r9
    jge     .Lcol_done_\@

    lea     0(,%r9,8), %rcx         /* offset = j*8 */

    movsd   (%r10,%rcx), %xmm1      /* src[i][j] */
    movsd   -8(%r10,%rcx), %xmm2    /* src[i][j-1] */
    addsd   %xmm2, %xmm1
    movsd   8(%r10,%rcx), %xmm2     /* src[i][j+1] */
    addsd   %xmm2, %xmm1
    movsd   (%rdi,%rcx), %xmm2      /* src[i-1][j] */
    addsd   %xmm2, %xmm1
    movsd   (%rsi,%rcx), %xmm2      /* src[i+1][j] */
    addsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   %xmm1, (%rdx,%rcx)

    inc     %r9
    jmp     .Lcol_loop_\@
.Lcol_done_\@:
    inc     %r8
    jmp     .Lrow_loop_\@
.Lrow_done_\@:
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          /* r12 = tsteps */
    mov     %rsi, %r13          /* r13 = n */
    mov     %rdx, %r14          /* r14 = A */
    mov     %rcx, %r15          /* r15 = B */

    mov     %r13, %rbx
    shl     $3, %rbx            /* rbx = n*8 (rowbytes) */

    lea     -1(%r13), %r11      /* r11 = n-1 (upper bound, exclusive) */

    movsd   .Lconst0_2(%rip), %xmm0

    test    %r12, %r12
    jz      .Ldone

.Louter:
    STENCIL %r14, %r15          /* A -> B */
    STENCIL %r15, %r14          /* B -> A */
    dec     %r12
    jnz     .Louter

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size jacobi2d, .-jacobi2d
