/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *  System V arguments:
 *      rdi = tsteps
 *      rsi = n
 *      rdx = A   (n x n, row-major, element (i,j) at A + 8*(i*n + j))
 *      rcx = B
 *
 *  Per time step:
 *      B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *      A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 *  for 1 <= i,j <= n-2.  Border elements are never written.
 *
 *  Register allocation inside the loops:
 *      rbx = source array base      rbp = destination array base
 *      r8  = t                      r9  = i
 *      r10 = j                      r11 = 8*n   (row pitch in bytes)
 *      r12 = &src[i-1][0]           r13 = &src[i][0]
 *      r14 = &src[i+1][0]           r15 = &dst[i][0]
 *      rax = scratch
 *      ymm15 = 0.2 broadcast to all four lanes
 */

    .text
    .p2align 4
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vbroadcastsd .LC0(%rip), %ymm15     /* 0.2 in every lane          */
    lea     (,%rsi,8), %r11             /* r11 = 8*n = row pitch      */
    xor     %r8d, %r8d                  /* t = 0                      */

.Lt_loop:
    cmp     %rdi, %r8
    jge     .Ldone

    mov     %rdx, %rbx                  /* pass 1: src = A, dst = B   */
    mov     %rcx, %rbp

.Lpass_loop:
    mov     $1, %r9                     /* i = 1                      */

.Lrow_loop:
    lea     -1(%rsi), %rax              /* rows: 1 <= i <= n-2        */
    cmp     %rax, %r9
    jge     .Lpass_done                 /* i >= n-1 -> rows finished  */

    /* build the four row pointers for this i */
    mov     %r9, %rax
    imul    %r11, %rax                  /* rax = i * 8*n              */
    mov     %rbx, %r13
    add     %rax, %r13                  /* r13 = &src[i][0]           */
    mov     %rbp, %r15
    add     %rax, %r15                  /* r15 = &dst[i][0]           */
    mov     %r13, %r12
    sub     %r11, %r12                  /* r12 = &src[i-1][0]         */
    mov     %r13, %r14
    add     %r11, %r14                  /* r14 = &src[i+1][0]         */

    mov     $1, %r10                    /* j = 1                      */

    /* vector part: 4 columns per iteration, valid while j <= n-5 */
    lea     -5(%rsi), %rax
.Lvec_loop:
    cmp     %rax, %r10
    jg      .Lvec_done
    vmovupd (%r13,%r10,8), %ymm0        /* src[i][j]                  */
    vaddpd  -8(%r13,%r10,8), %ymm0, %ymm0   /* + src[i][j-1]          */
    vaddpd   8(%r13,%r10,8), %ymm0, %ymm0   /* + src[i][j+1]          */
    vaddpd  (%r14,%r10,8), %ymm0, %ymm0     /* + src[i+1][j]          */
    vaddpd  (%r12,%r10,8), %ymm0, %ymm0     /* + src[i-1][j]          */
    vmulpd  %ymm15, %ymm0, %ymm0        /* * 0.2                      */
    vmovupd %ymm0, (%r15,%r10,8)        /* dst[i][j] = ...            */
    add     $4, %r10
    jmp     .Lvec_loop
.Lvec_done:

    /* scalar remainder: remaining columns while j <= n-2 */
    lea     -2(%rsi), %rax
.Lscal_loop:
    cmp     %rax, %r10
    jg      .Lrow_done
    vmovsd  (%r13,%r10,8), %xmm0        /* src[i][j]                  */
    vaddsd  -8(%r13,%r10,8), %xmm0, %xmm0   /* + src[i][j-1]          */
    vaddsd   8(%r13,%r10,8), %xmm0, %xmm0   /* + src[i][j+1]          */
    vaddsd  (%r14,%r10,8), %xmm0, %xmm0     /* + src[i+1][j]          */
    vaddsd  (%r12,%r10,8), %xmm0, %xmm0     /* + src[i-1][j]          */
    vmulsd  %xmm15, %xmm0, %xmm0        /* * 0.2                      */
    vmovsd  %xmm0, (%r15,%r10,8)        /* dst[i][j] = ...            */
    inc     %r10
    jmp     .Lscal_loop
.Lrow_done:

    inc     %r9
    jmp     .Lrow_loop

.Lpass_done:
    /* swap src/dst; when dst becomes B again both passes of the
       current time step are complete */
    mov     %rbx, %rax
    mov     %rbp, %rbx
    mov     %rax, %rbp
    cmp     %rcx, %rbp
    jne     .Lpass_loop

    inc     %r8
    jmp     .Lt_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
