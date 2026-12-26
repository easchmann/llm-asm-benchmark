    .text
    .globl jacobi1d
    .type jacobi1d, @function
/*
   Arguments:
   rdi = tsteps
   rsi = n
   rdx = A
   rcx = B
*/
jacobi1d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* If n <= 2, do nothing */
    mov     $3, %rax
    cmp     %rsi, %rax
    jg      .done

    /* Set up loop limits */
    mov     %rsi, %r12              /* r12 = n */
    sub     $2, %r12                /* r12 = n-2 (last index to write) */
    mov     %rdi, %r13              /* r13 = tsteps */
    mov     %rdx, %r14              /* r14 = A */
    mov     %rcx, %r15              /* r15 = B */

    /* Main time loop */
    xor     %r8, %r8                /* t = 0 */
.time_loop:
    cmp     %r13, %r8
    jge     .done

    /* First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 */
    /* Process i=1 */
    movsd   (%r14), %xmm0           /* A[0] */
    addsd   8(%r14), %xmm0          /* A[1] */
    addsd   16(%r14), %xmm0         /* A[2] */
    divsd   .three(%rip), %xmm0
    movsd   %xmm0, 8(%r15)          /* B[1] */

    /* Process i=2 to n-2, scalar version for correctness */
    mov     $2, %rax                /* i = 2 */
    mov     %r12, %rcx              /* rcx = n-2 (last index) */

.scalar_loop1:
    cmp     %rcx, %rax
    jg      .second_pass
    movsd   -8(%r14,%rax,8), %xmm0  /* A[i-1] */
    addsd   (%r14,%rax,8), %xmm0    /* A[i] */
    addsd   8(%r14,%rax,8), %xmm0   /* A[i+1] */
    divsd   .three(%rip), %xmm0
    movsd   %xmm0, (%r15,%rax,8)    /* B[i] */
    inc     %rax
    jmp     .scalar_loop1

.second_pass:
    /* Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 */
    /* Process i=1 */
    movsd   (%r15), %xmm0           /* B[0] */
    addsd   8(%r15), %xmm0          /* B[1] */
    addsd   16(%r15), %xmm0         /* B[2] */
    divsd   .three(%rip), %xmm0
    movsd   %xmm0, 8(%r14)          /* A[1] */

    /* Process i=2 to n-2 */
    mov     $2, %rax                /* i = 2 */
    mov     %r12, %rcx              /* rcx = n-2 */

.scalar_loop2:
    cmp     %rcx, %rax
    jg      .time_loop_end
    movsd   -8(%r15,%rax,8), %xmm0  /* B[i-1] */
    addsd   (%r15,%rax,8), %xmm0    /* B[i] */
    addsd   8(%r15,%rax,8), %xmm0   /* B[i+1] */
    divsd   .three(%rip), %xmm0
    movsd   %xmm0, (%r14,%rax,8)    /* A[i] */
    inc     %rax
    jmp     .scalar_loop2

.time_loop_end:
    inc     %r8                     /* t++ */
    jmp     .time_loop

.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 16
.three:
    .double 3.0
