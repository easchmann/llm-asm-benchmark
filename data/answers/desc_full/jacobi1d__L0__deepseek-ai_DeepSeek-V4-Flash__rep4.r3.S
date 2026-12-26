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
    /* Process from i=1 to i=n-2 */
    mov     $1, %rax                /* i = 1 */
    
    /* Calculate number of elements to process = n-2 */
    mov     %r12, %rcx              /* rcx = n-2 */
    
    /* Process scalar elements first to handle any misalignment */
    /* Process i=1 */
    movsd   (%r14), %xmm0           /* A[0] */
    addsd   8(%r14), %xmm0          /* A[1] */
    addsd   16(%r14), %xmm0         /* A[2] */
    divsd   .three(%rip), %xmm0
    movsd   %xmm0, 8(%r15)          /* B[1] */
    inc     %rax                    /* i = 2 */
    sub     $1, %rcx                /* rcx = n-3 remaining */
    
    /* Vectorized main loop for remaining elements */
    /* Process 4 elements at a time */
    mov     %rcx, %rdx
    sar     $2, %rdx                /* rdx = floor((n-3)/4) */
    test    %rdx, %rdx
    jle     .scalar_pass1_remainder

    /* Setup pointers for vector loads */
    lea     (%r14,%rax,8), %r9      /* r9 = &A[i] */
    lea     (%r15,%rax,8), %r10     /* r10 = &B[i] */

.vector_pass1:
    movupd   -8(%r9), %xmm0         /* A[i-1] */
    movupd   (%r9), %xmm1           /* A[i] */
    movupd   8(%r9), %xmm2          /* A[i+1] */
    addpd    %xmm1, %xmm0
    addpd    %xmm2, %xmm0
    mulpd    .one_third(%rip), %xmm0
    movupd   %xmm0, -8(%r10)        /* B[i] */
    
    add     $32, %r9                /* advance by 4 doubles */
    add     $32, %r10
    add     $4, %rax                /* i += 4 */
    dec     %rdx
    jnz     .vector_pass1

    /* Handle remaining elements (0-3) */
.scalar_pass1_remainder:
    mov     %rcx, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .second_pass

.scalar_loop1:
    movsd   -8(%r14,%rax,8), %xmm0  /* A[i-1] */
    addsd   (%r14,%rax,8), %xmm0    /* A[i] */
    addsd   8(%r14,%rax,8), %xmm0   /* A[i+1] */
    divsd   .three(%rip), %xmm0
    movsd   %xmm0, (%r15,%rax,8)    /* B[i] */
    inc     %rax
    dec     %rdx
    jnz     .scalar_loop1

.second_pass:
    /* Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 */
    mov     $1, %rax                /* i = 1 */
    
    /* Process i=1 */
    movsd   (%r15), %xmm0           /* B[0] */
    addsd   8(%r15), %xmm0          /* B[1] */
    addsd   16(%r15), %xmm0         /* B[2] */
    divsd   .three(%rip), %xmm0
    movsd   %xmm0, 8(%r14)          /* A[1] */
    inc     %rax                    /* i = 2 */
    sub     $1, %rcx                /* rcx = n-3 remaining */

    /* Vectorized main loop */
    mov     %rcx, %rdx
    sar     $2, %rdx
    test    %rdx, %rdx
    jle     .scalar_pass2_remainder

    lea     (%r15,%rax,8), %r9      /* r9 = &B[i] */
    lea     (%r14,%rax,8), %r10     /* r10 = &A[i] */

.vector_pass2:
    movupd   -8(%r9), %xmm0         /* B[i-1] */
    movupd   (%r9), %xmm1           /* B[i] */
    movupd   8(%r9), %xmm2          /* B[i+1] */
    addpd    %xmm1, %xmm0
    addpd    %xmm2, %xmm0
    mulpd    .one_third(%rip), %xmm0
    movupd   %xmm0, -8(%r10)        /* A[i] */
    
    add     $32, %r9
    add     $32, %r10
    add     $4, %rax
    dec     %rdx
    jnz     .vector_pass2

.scalar_pass2_remainder:
    mov     %rcx, %rdx
    and     $3, %rdx
    test    %rdx, %rdx
    jz      .time_loop_end

.scalar_loop2:
    movsd   -8(%r15,%rax,8), %xmm0  /* B[i-1] */
    addsd   (%r15,%rax,8), %xmm0    /* B[i] */
    addsd   8(%r15,%rax,8), %xmm0   /* B[i+1] */
    divsd   .three(%rip), %xmm0
    movsd   %xmm0, (%r14,%rax,8)    /* A[i] */
    inc     %rax
    dec     %rdx
    jnz     .scalar_loop2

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
