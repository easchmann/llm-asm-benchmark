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
    lea     -2(%rsi), %r12          /* r12 = n-2 (last index to write) */
    mov     %rdi, %r13              /* r13 = tsteps */
    mov     %rdx, %r14              /* r14 = A */
    mov     %rcx, %r15              /* r15 = B */

    /* Main time loop */
    xor     %r8, %r8                /* t = 0 */
.time_loop:
    cmp     %r13, %r8
    jge     .done

    /* First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 */
    mov     $1, %rax                /* i = 1 */
    lea     -1(%r12), %rcx          /* n-3 (number of elements to process) */
    
    /* Vectorized: process in chunks of 4 */
    mov     %rcx, %rdx
    sar     $2, %rdx                /* chunks of 4 */
    test    %rdx, %rdx
    jle     .scalar_pass1

.vector_pass1:
    /* Load A[i-1], A[i], A[i+1] for 4 elements */
    movupd   -8(%r14,%rax,8), %xmm0    /* A[i-1] */
    movupd   (%r14,%rax,8), %xmm1      /* A[i] */
    movupd   8(%r14,%rax,8), %xmm2     /* A[i+1] */
    addpd    %xmm1, %xmm0
    addpd    %xmm2, %xmm0
    mulpd    .one_third(%rip), %xmm0
    movupd   %xmm0, -8(%r15,%rax,8)    /* B[i] */

    movupd   0(%r14,%rax,8), %xmm3     /* A[i] for next 4 */
    movupd   8(%r14,%rax,8), %xmm4
    movupd   16(%r14,%rax,8), %xmm5
    addpd    %xmm4, %xmm3
    addpd    %xmm5, %xmm3
    mulpd    .one_third(%rip), %xmm3
    movupd   %xmm3, (%r15,%rax,8)      /* B[i+1] */

    add     $8, %rax                /* i += 8 */
    dec     %rdx
    jnz     .vector_pass1

    /* Handle remaining elements */
    mov     %rcx, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .second_pass

.scalar_pass1:
    mov     $1, %rax                /* i = 1 */
.scalar_loop1:
    cmp     %r12, %rax
    jg      .second_pass
    
    movsd   -8(%r14,%rax,8), %xmm0  /* A[i-1] */
    addsd   (%r14,%rax,8), %xmm0    /* A[i] */
    addsd   8(%r14,%rax,8), %xmm0   /* A[i+1] */
    divsd   .three(%rip), %xmm0
    movsd   %xmm0, -8(%r15,%rax,8)  /* B[i] */
    inc     %rax
    jmp     .scalar_loop1

.second_pass:
    /* Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 */
    mov     $1, %rax                /* i = 1 */
    mov     %rcx, %rdx              /* n-3 */
    sar     $2, %rdx
    test    %rdx, %rdx
    jle     .scalar_pass2

.vector_pass2:
    movupd   -8(%r15,%rax,8), %xmm0    /* B[i-1] */
    movupd   (%r15,%rax,8), %xmm1      /* B[i] */
    movupd   8(%r15,%rax,8), %xmm2     /* B[i+1] */
    addpd    %xmm1, %xmm0
    addpd    %xmm2, %xmm0
    mulpd    .one_third(%rip), %xmm0
    movupd   %xmm0, -8(%r14,%rax,8)    /* A[i] */

    movupd   0(%r15,%rax,8), %xmm3     /* B[i] for next 4 */
    movupd   8(%r15,%rax,8), %xmm4
    movupd   16(%r15,%rax,8), %xmm5
    addpd    %xmm4, %xmm3
    addpd    %xmm5, %xmm3
    mulpd    .one_third(%rip), %xmm3
    movupd   %xmm3, (%r14,%rax,8)      /* A[i+1] */

    add     $8, %rax
    dec     %rdx
    jnz     .vector_pass2

    /* Handle remaining */
    mov     %rcx, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .time_loop_end

.scalar_pass2:
    mov     $1, %rax                /* i = 1 */
.scalar_loop2:
    cmp     %r12, %rax
    jg      .time_loop_end
    
    movsd   -8(%r15,%rax,8), %xmm0  /* B[i-1] */
    addsd   (%r15,%rax,8), %xmm0    /* B[i] */
    addsd   8(%r15,%rax,8), %xmm0   /* B[i+1] */
    divsd   .three(%rip), %xmm0
    movsd   %xmm0, -8(%r14,%rax,8)  /* A[i] */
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
.one_third:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
.three:
    .double 3.0
